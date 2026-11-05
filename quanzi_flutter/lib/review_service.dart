/// 内容审核服务：
/// - 读取/保存平台设置（AI 托管开关、模型、审核标准提示词、管理员名单）
/// - 发布/编辑后按设置执行 AI 托管审核（云服务免密钥 LLM）
/// - 管理员人工通过/拒绝
library;

import 'dart:convert';

import 'app_state.dart';
import 'cloud_data.dart';

class ReviewSettings {
  bool aiEnabled;
  String aiModel;
  String aiPrompt;
  List<String> adminUids;

  ReviewSettings({
    this.aiEnabled = false,
    this.aiModel = 'glm-5.3-flash',
    this.aiPrompt = '',
    this.adminUids = const [],
  });

  bool isAdmin(String uid) => adminUids.contains(uid);
}

class ReviewService {
  ReviewService._();

  static const _fallbackPrompt =
      '你是社区内容审核员。判断标题与简介是否包含：广告营销、色情低俗、'
      '赌博诈骗、政治敏感、违法违禁内容。只输出严格 JSON：'
      '{"verdict":"pass"} 或 {"verdict":"reject","reason":"简短理由"}';

  /// 读取平台设置（RLS：所有人可读）。
  static Future<ReviewSettings> getSettings() async {
    final s = ReviewSettings();
    final res = await CloudData.dbSelect({'table': 'settings'});
    if (res['error'] != null) return s;
    for (final e in (res['data'] as List? ?? [])) {
      final r = Map<String, dynamic>.from(e as Map);
      final v = r['value'];
      switch (r['key']) {
        case 'ai_review_enabled':
          s.aiEnabled = v == true;
          break;
        case 'ai_review_model':
          s.aiModel = v?.toString() ?? s.aiModel;
          break;
        case 'ai_review_prompt':
          s.aiPrompt = v?.toString() ?? '';
          break;
        case 'admin_uids':
          s.adminUids = (v as List?)?.map((e) => e.toString()).toList() ?? [];
          break;
      }
    }
    if (s.aiPrompt.isEmpty) s.aiPrompt = _fallbackPrompt;
    return s;
  }

  /// 保存设置（RLS：仅管理员可写）。全部走 upsert。
  static Future<bool> saveSettings(ReviewSettings s) async {
    final entries = <String, String>{
      'ai_review_enabled': s.aiEnabled ? 'true' : 'false',
      'ai_review_model': jsonEncode(s.aiModel),
      'ai_review_prompt': jsonEncode(s.aiPrompt),
      'admin_uids': jsonEncode(s.adminUids),
    };
    for (final e in entries.entries) {
      final r = await CloudData.dbUpsert({
        'table': 'settings',
        'row': {
          'key': e.key,
          'value': jsonDecode(
              e.key == 'ai_review_enabled' ? e.value : e.value),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        'conflict': 'key',
      });
      if (r['error'] != null) return false;
    }
    return true;
  }

  /// AI 审核一条内容。返回 (verdict, reason)；调用失败返回 (null, err)。
  static Future<(String?, String?)> aiReview(
      String title, String content, ReviewSettings s) async {
    final userMsg = '标题：$title\n简介：${content.isEmpty ? '（无）' : content}';
    final res = await CloudData.llmChat({
      'model': s.aiModel,
      'messages': [
        {'role': 'system', 'content': s.aiPrompt},
        {'role': 'user', 'content': userMsg},
      ],
    });
    if (res['error'] != null) {
      return (null, (res['error'] as Map)['message']?.toString());
    }
    final data = res['data'];
    final text = data is Map ? (data['text'] ?? '').toString() : '';
    return _parseVerdict(text);
  }

  /// 从模型输出中解析 verdict JSON（容错：剥 markdown 围栏、抓第一个花括号块、
  /// 兼容模型照抄无引号示例的 `{verdict: pass}` 形式）。
  static (String?, String?) _parseVerdict(String text) {
    var t = text.trim();
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(t);
    if (fence != null) t = fence.group(1)!.trim();
    final start = t.indexOf('{');
    final end = t.lastIndexOf('}');
    if (start >= 0 && end > start) {
      final body = t.substring(start, end + 1);
      // 1) 标准 JSON
      try {
        final j = jsonDecode(body);
        if (j is Map) {
          final verdict = (j['verdict'] ?? '').toString();
          if (verdict == 'pass' || verdict == 'reject') {
            return (verdict, j['reason']?.toString());
          }
        }
      } catch (_) {}
      // 2) 非标准 JSON：把无引号 key/value 补上引号再试
      try {
        final fixed = body
            .replaceAll(RegExp(r'(\{|,)\s*verdict\s*:', multiLine: true),
                '{"verdict":')
            .replaceAll(RegExp(r',\s*reason\s*:'), ',"reason":');
        final j = jsonDecode(fixed);
        if (j is Map) {
          final verdict = (j['verdict'] ?? '').toString();
          if (verdict == 'pass' || verdict == 'reject') {
            return (verdict, j['reason']?.toString());
          }
        }
      } catch (_) {}
    }
    // 3) 关键词兜底（reject 优先，宁可误杀转人工）
    if (t.contains('reject') || t.contains('不通过')) {
      return ('reject', t);
    }
    if (t.contains('pass') || t.contains('通过')) return ('pass', null);
    return (null, '无法解析模型输出: ${t.length > 120 ? t.substring(0, 120) : t}');
  }

  /// 把审核结论写回 notes。verdict: pass | reject | pending。
  static Future<bool> applyDecision(int noteId, String verdict,
      {String? reason, String by = 'ai'}) async {
    final r = await CloudData.dbUpdateWhere({
      'table': 'notes',
      'match': {'id': noteId},
      'patch': {
        'status': verdict == 'pass' ? 'approved' : verdict,
        'review_note': reason,
        'reviewed_by': by,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      },
    });
    return r['error'] == null;
  }

  /// 发布/编辑后的审核入口：
  /// - AI 托管开 → pending → AI 审 → approved / rejected
  /// - AI 托管关 → 直接 approved
  static Future<String> reviewAfterPublish(
      int noteId, String title, String content) async {
    final s = await getSettings();
    if (!s.aiEnabled) return 'approved';
    final (verdict, reason) = await aiReview(title, content, s);
    if (verdict == null) {
      // 模型调用失败：留在 pending 等人工
      await applyDecision(noteId, 'pending', reason: reason, by: 'system');
      return 'pending';
    }
    await applyDecision(noteId, verdict == 'pass' ? 'pass' : 'reject',
        reason: reason, by: 'ai');
    return verdict == 'pass' ? 'approved' : 'rejected';
  }

  /// 管理员人工审核。verdict: pass | reject。
  static Future<bool> manualReview(int noteId, bool pass,
      {String? reason}) async {
    return applyDecision(noteId, pass ? 'pass' : 'reject',
        reason: reason ?? (pass ? '人工审核通过' : '人工审核不通过'), by: 'admin');
  }

  /// 当前用户是否管理员（admin_uids 里含自己 uid）。
  static Future<bool> isCurrentUserAdmin() async {
    final uid = appState.cloudUid;
    if (uid == null || uid.isEmpty) return false;
    final s = await getSettings();
    return s.isAdmin(uid);
  }
}
