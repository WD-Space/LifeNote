/// 站点域名白名单：只有名单内的域名才能访问本应用。
///
/// 设计取舍：
/// - 配置放在 settings 表（site_allowlist / site_allowlist_enabled），管理员在后台改，改完即时生效；
/// - 未配置、或云端不可用时一律放行（fail-open）：白名单是运营管控手段，
///   不该因为云服务抖动就让整站打不开；
/// - 本地开发域名（localhost / 127.0.0.1 / 10.0.2.2 等）始终放行，否则本地开发要先改配置；
/// - 支持 *.example.com 通配与 .example.com 写法；
/// - 只校验「当前页面自身的域名」：iframe 父页面域名会因站内跳转产生 referrer，
///   拿它做判定容易误伤，因此不纳入。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'cloud_data.dart';
import 'config.dart';

class SiteGuard extends ChangeNotifier {
  SiteGuard._();
  static final SiteGuard instance = SiteGuard._();

  /// 白名单是否生效（关掉 = 不做域名限制）
  bool enabled = true;

  /// 放行域名列表，支持 *.example.com
  List<String> allowlist = const [];

  /// 是否已成功拉到云端配置
  bool loaded = false;

  /// 启动时拉取配置；失败保持放行。
  Future<void> load() async {
    try {
      final res = await CloudData.dbSelect({'table': 'settings'});
      if (res['error'] != null || res['data'] is! List) return;
      var en = true;
      var list = <String>[];
      for (final e in (res['data'] as List)) {
        if (e is! Map) continue;
        final key = (e['key'] ?? '').toString();
        final v = e['value'];
        if (key == 'site_allowlist_enabled') {
          en = v == true || v?.toString() == 'true';
        } else if (key == 'site_allowlist') {
          list = _stringList(v);
        }
      }
      enabled = en;
      allowlist = list;
      loaded = true;
      notifyListeners();
    } catch (_) {
      // 云端不可用：保持放行
    }
  }

  static List<String> _stringList(dynamic v) {
    if (v is List) {
      return v
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    if (v is String) {
      final t = v.trim();
      if (t.isEmpty) return const [];
      if (t.startsWith('[')) {
        try {
          final d = jsonDecode(t);
          if (d is List) return _stringList(d);
        } catch (_) {/* 不是 JSON，按分隔符解析 */}
      }
      return t
          .split(RegExp(r'[\n,;，；]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  /// 编译期基础放行名单（自有域名，不依赖任何网络请求）
  static List<String> get baseAllowlist => _stringList(kSiteBaseAllowlist);

  /// 当前访问是否被允许。
  ///
  /// 分层判定：
  /// 1. 本地开发地址 → 放行；
  /// 2. 编译期基础名单命中 → 放行（自有域名不依赖云端，云服务挂了也能开）；
  /// 3. 其余域名以云端白名单为准（管理端可动态增删）；
  /// 4. 云端配置读不到（非授权 Origin 会被 CORS 拦）→ 拦截，
  ///    此时页面本来也拿不到任何数据，直接给出明确提示比停在空骨架屏更好。
  bool get allowed {
    final host = currentHost;
    if (host.isEmpty) return true; // App 端或取不到域名 → 不限制
    if (isLocalHost(host)) return true; // 本地开发

    final base = baseAllowlist;
    if (base.isNotEmpty) {
      if (isAllowedHost(host, base)) return true;
      if (!loaded) return false; // 名单里没有，且读不到云端配置 → 拦截
    } else {
      // 构建时没注入基础名单：退化为纯云端判定，读不到就放行（避免误锁全站）
      if (!loaded) return true;
    }
    if (!enabled) return true;
    if (allowlist.isEmpty) return true; // 未配置名单 → 不限制
    return isAllowedHost(host);
  }

  /// 当前页面域名（Web 为访问域名；App 端为空串）
  static String get currentHost {
    try {
      final h = Uri.base.host.trim().toLowerCase();
      if (h.isEmpty) return '';
      // file:// 之类不是真实站点域名
      if (!Uri.base.scheme.startsWith('http')) return '';
      return h;
    } catch (_) {
      return '';
    }
  }

  /// 本地开发域名：始终放行
  static bool isLocalHost(String host) {
    final h = host.trim().toLowerCase();
    if (h.isEmpty) return true;
    if (h == 'localhost' || h.endsWith('.localhost')) return true;
    if (h == '127.0.0.1' || h.startsWith('127.') || h == '0.0.0.0') return true;
    if (h == '10.0.2.2' || h == '10.0.3.2') return true; // Android 模拟器
    if (h == '::1' || h == '[::1]') return true;
    if (h.endsWith('.local')) return true; // 局域网调试
    // 私有网段：局域网真机调试
    if (h.startsWith('192.168.') || h.startsWith('10.')) return true;
    final m = RegExp(r'^172\.(\d{1,3})\.').firstMatch(h);
    if (m != null) {
      final seg = int.tryParse(m.group(1)!) ?? 0;
      if (seg >= 16 && seg <= 31) return true;
    }
    return false;
  }

  /// 单个域名是否命中白名单规则
  static bool isAllowedHost(String host, [List<String>? rules]) {
    final list = rules ?? instance.allowlist;
    final h = host.trim().toLowerCase();
    if (h.isEmpty) return true;
    for (final raw in list) {
      final rule = raw.trim().toLowerCase();
      if (rule.isEmpty) continue;
      if (rule.startsWith('*.')) {
        final suffix = rule.substring(1); // ".example.com"
        if (h.endsWith(suffix) && h.length > suffix.length) return true;
        continue;
      }
      if (rule.startsWith('.')) {
        if (h.endsWith(rule)) return true;
        continue;
      }
      if (h == rule) return true;
    }
    return false;
  }

  /// 供管理端展示：把域名拆成可读形式
  static List<String> prettyHosts(List<String> hosts) =>
      hosts.map((e) => e.trim()).where((e) => e.isNotEmpty).toList(growable: false);

  /// 保存白名单配置（管理端调用）。写入 settings 表并立即在本地生效。
  /// 权限由 settings 表的 RLS 兜底：非管理员写入会被拦下。
  static Future<bool> save({
    required bool enabled,
    required List<String> hosts,
  }) async {
    final clean = hosts
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList(growable: false);
    final entries = <String, dynamic>{
      'site_allowlist_enabled': enabled,
      'site_allowlist': clean,
    };
    for (final e in entries.entries) {
      final r = await CloudData.dbUpsert({
        'table': 'settings',
        'row': {
          'key': e.key,
          'value': e.value,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        'conflict': 'key',
      });
      if (r['error'] != null) return false;
    }
    instance
      ..enabled = enabled
      ..allowlist = clean
      ..loaded = true
      ..notifyListeners();
    return true;
  }
}
