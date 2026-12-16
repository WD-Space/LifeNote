/// 全局应用状态：会话态、简易导航栈、toast。
/// 列表数据由各个页面自行通过 bridge 拉取并解析，状态层只持有会话级信息，
/// 避免缓存过期，也便于后续接真实后端。
library;

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'bridge/bridge.dart';
import 'cloud_auth.dart';
import 'local/local_bridge.dart';
import 'cloud_data.dart';
import 'kv.dart';

class PageState {
  final String id;
  final dynamic args;
  PageState(this.id, [this.args]);
}

class AppState extends ChangeNotifier {
  bool loggedIn = false;

  /// 首屏即游客首页：未登录也能逛，登录页只在触发需要登录的操作时压栈出现。
  String step = 'home';

  /// 游客浏览：未登录、不写数据，只看首页与发现页的公开内容。
  bool guest = false;
  /// 云服务已初始化（只代表配置可用，不代表已登录）。
  bool cloudReady = false;
  /// 是否已经提示过「云端不可达，已切到本地内容」（同一次会话只提示一次）
  bool cloudFallbackNotified = false;
  /// 因未登录被拦截时记录原因，登录页顶部展示。
  String? loginHint;
  /// 被拦截时想去的页面，登录成功后跳回。
  String? _pendingTab;
  bool incognito = false;
  List<String> interests = [];
  List<String> joinedEvents = []; // 我报名的活动 id
  List<String> publishedEvents = []; // 我发起的活动 id
  int unread = 0;

  /// 是否具备写操作权限（云端登录或本地演示登录）。
  bool get authed => loggedIn || demoMode;

  /// 需要登录才能进入的页面（云社交/管理页）。
  static const Set<String> authPages = {
    'message',
    'profile',
    'publish',
    'settings',
    'aiSettings',
    'admin',
    'notify',
    'chat',
    'editProfile',
    'accountSecurity',
  };

  /// 本机壳里这些属于「本机空间」操作：离线、未登录也能用。
  /// 只有点赞/评论/关注/私信/广场发布等云社交动作才需要登录。
  static const Set<String> _localPages = {
    'profile',
    'publish',
    'settings',
    'aiSettings',
    'editProfile',
    'accountSecurity',
  };

  /// 云端会话（WorkBuddy 身份认证）。demoLogin 走演示通道时为 null。
  String? cloudName;
  String? cloudAccount;
  /// 云端用户 id（数据库 owner_id / 存储路径前缀）。
  String? cloudUid;
  bool demoMode = false;

  // —— 账号绑定（三号归一）——
  /// 主账号 uid。当前登录身份本身就是主账号时为 null。
  String? primaryUid;
  /// 账号组内全部 uid（当前身份 + 主账号 + 其他绑定身份）。
  List<String> groupUids = [];
  /// 组内绑定关系行（设置页展示用）：{id, primary_uid, linked_uid, provider, label}。
  List<Map<String, dynamic>> identityRows = [];
  /// 组内「登录身份」行（account_identities）：{uid, provider, label}。
  /// 账号与安全页据此展示「已绑定的登录方式」——同一账号用不同方式登录过几次，
  /// 每种方式都会留下一条记录，避免只显示当前这一种。
  List<Map<String, dynamic>> identities = [];
  /// 本次会话实际使用的登录方式（email / wechat / workbuddy）。
  /// 云端会话只回用户信息、不告诉我们用的是哪种方式，所以在登录时记录下来。
  String? sessionProvider;

  static const _providerKey = 'qz_login_provider';

  /// 当前登录方式；老会话没有记录时按账号形态兜底（邮箱是默认登录方式）。
  String? get loginProvider {
    final p = sessionProvider;
    if (p != null && p.isNotEmpty) return p;
    final acct = cloudAccount ?? '';
    if (acct.contains('@')) return 'email';
    return 'email';
  }

  /// 当前登录方式是否已确认（老会话只能兜底推断，不作数）。
  bool get loginProviderKnown =>
      (sessionProvider ?? '').isNotEmpty || (cloudAccount ?? '').contains('@');

  /// 对外展示身份：绑定了其他登录方式时统一用主账号。
  String? get displayUid => primaryUid ?? cloudUid;
  /// 当前会话是否为「绑定方式登录」（非主账号本体）。
  bool get isLinkedLogin => primaryUid != null && primaryUid != cloudUid;
  /// 展示昵称：绑定后统一用主账号资料昵称。
  String get displayName => (cloudName?.isNotEmpty ?? false) ? cloudName! : '圈友';

  static String providerLabel(String provider) =>
      switch (provider) {
        'email' => '邮箱',
        'wechat' => '微信',
        'workbuddy' => 'WorkBuddy',
        _ => provider,
      };

  String? _toast;
  String? get toast => _toast;
  Timer? _toastTimer;

  final List<PageState> _stack = [];

  /// 触发登录前的页面栈快照：登录成功后回到原位置，而不是把用户甩回首页。
  List<PageState> _stackBeforeAuth = [];

  /// 当前页是否有下层页面可返回（登录页压栈时用）。
  bool get canGoBack => _stack.length > 1;

  // 主底部导航对应的四个页面
  static const List<String> tabs = ['feed', 'discover', 'message', 'profile'];

  bool get inHome => step == 'home';
  PageState get current => _stack.isEmpty ? PageState('feed') : _stack.last;
  bool get showNav => inHome && tabs.contains(current.id);

  void init() => _refreshState();

  /// 启动时恢复云端会话：
  /// 1) 处理 OAuth 回调（微信 / WorkBuddy，按 provider 分发，先于任何路由）；
  /// 2) 无回调则 getSession 恢复已有会话；
  /// 3) 有会话 → 直接进入应用；无会话 → 停留登录页。
  Future<void> restoreCloudSession() async {
    final ok = await CloudAuth.init();
    cloudReady = ok;
    if (!ok) {
      loginHint = '云服务连接失败，登录与授权暂不可用，请刷新页面重试';
      notifyListeners();
      return; // 未配置 publicConfig（如本地裸跑）：停留登录页并提示
    }
    String? err;
    /// 本次是通过哪个 OAuth 回调进来的（决定登录方式）。
    String? oauthProvider;
    if (CloudAuth.isOAuthCallback) {
      final provider = CloudAuth.callbackProvider;
      if (provider == 'wechat' || provider == 'workbuddy') {
        oauthProvider = provider;
        final res = await CloudAuth.handleCallback(provider);
        final e = res['error'];
        if (e is Map && (e['message'] ?? '').toString().isNotEmpty) {
          err = e['message'].toString();
        }
      } else {
        err = '授权回调缺少有效的登录方式，请重新登录。';
      }
      CloudAuth.cleanCallbackUrl();
      if (err != null) {
        showToast(err);
        notifyListeners();
        return;
      }
    }
    Map<String, dynamic> session;
    try {
      session = await CloudAuth.getSession();
    } catch (_) {
      // 恢复失败不阻塞进入应用（停留登录页可重新登录）
      notifyListeners();
      return;
    }
    final data = session['data'];
    if (data is Map && data['user'] != null) {
      final u = data['user'] as Map;
      cloudUid = (u['id'] ?? '').toString().isEmpty
          ? null
          : (u['id'] as String?) ?? u['id'].toString();
      cloudName = (u['name'] ?? '').toString().isEmpty
          ? null
          : (u['name'] as String?) ?? u['name'].toString();
      var acct = (u['email'] ?? u['phone'] ?? u['name'] ?? '').toString();
      // 会话恢复路径可能拿不到邮箱：补拉一次完整用户信息
      if (acct.isEmpty) {
        try {
          final me = await CloudAuth.getUser();
          final md = me['data'];
          if (md is Map) {
            acct = ((md['email'] ?? md['phone'] ?? md['name'] ?? '')).toString();
            if ((md['name'] ?? '').toString().isNotEmpty && cloudName == null) {
              cloudName = md['name'].toString();
            }
          }
        } catch (_) {}
      }
      cloudAccount = acct.isEmpty ? '已登录' : acct;
      _applyProvider(user: Map<String, dynamic>.from(u), hint: oauthProvider);
      demoMode = false;
      guest = false;
      loggedIn = true;
      unread = 0; // 云端模式无演示假角标
      // 记下这次用的登录方式（同一账号可以有多种），再解析账号组
      await _recordIdentity();
      await _resolveAccount();
      // 昵称以 user_profiles 为真源：OAuth 的 name 可能是英文账号名，
      // 登录后同步覆盖，保证「个人中心 / 作品署名 / 评论」三处一致。
      await _syncDisplayName();
      final finishedLink = await _maybeFinishLinking();
      if (finishedLink) {
        notifyListeners();
        return;
      }
      step = 'home';
      _stack.clear();
      _stack.add(PageState('feed'));
    }
    notifyListeners();
  }

  /// 登录页云认证成功后调用（OTP 登录或 OAuth 回调后的手动入口）。
  /// 是否进兴趣引导由云端 user_profiles 决定——做过一次就不再问。
  void cloudSignedIn({String? name, String? account, String? provider}) {
    cloudName = name;
    cloudAccount = account;
    _applyProvider(hint: provider);
    demoMode = false;
    guest = false;
    loginHint = null;
    loggedIn = true;
    unread = 0; // 云端模式无演示假角标
    step = 'loading';
    _fetchUid();
    _routeAfterLogin();
    notifyListeners();
  }

  /// 查 user_profiles.onboarded 决定进首页还是兴趣引导。
  Future<void> _routeAfterLogin() async {
    // 等 uid 到位（verifyOtp 只回 name）
    for (var i = 0; i < 6 && (cloudUid == null || cloudUid!.isEmpty); i++) {
      await Future.delayed(const Duration(milliseconds: 400));
      await _fetchUid();
    }
    // 记下这次用的登录方式，再解析账号组 + 绑定流程收尾（可能回到登录页）
    await _recordIdentity();
    await _resolveAccount();
    // 与会话恢复路径一致：用资料页昵称覆盖 OAuth 账号名，避免署名分裂。
    await _syncDisplayName();
    final finishedLink = await _maybeFinishLinking();
    if (finishedLink) {
      notifyListeners();
      return;
    }
    var onboarded = false;
    try {
      // 兴趣引导按登录身份各自记录（写路径 RLS 只允许本人 uid）
      final r = await CloudData.dbSelect({
        'table': 'user_profiles',
        'eq': {'uid': cloudUid ?? ''},
        'single': true,
      });
      final d = r['data'];
      if (d is Map) onboarded = d['onboarded'] == true;
    } catch (_) {}
    step = onboarded ? 'home' : 'onboarding';
    if (step == 'home') {
      // 登录完成：关掉登录页并回到触发登录的位置
      _restoreAfterAuth();
    }
    notifyListeners();
  }

  /// 补拉云端用户 id（verifyOtp 只回 name，id 供数据/存储使用）。
  Future<void> _fetchUid() async {
    try {
      final u = await CloudAuth.getUser();
      final d = u['data'];
      if (d is Map && (d['id'] ?? '').toString().isNotEmpty) {
        cloudUid = d['id'].toString();
        if (sessionProvider == null) {
          _applyProvider(user: Map<String, dynamic>.from(d));
        }
        notifyListeners();
      }
    } catch (_) {/* 会话恢复路径会再填一次 */}
  }

  /// 记录本次会话的登录方式：显式提示 > 本地留存 > 云端用户信息推断。
  void _applyProvider({Map<String, dynamic>? user, String? hint}) {
    final p = hint ??
        kvGet(_providerKey) ??
        (user == null ? null : _providerFromUser(user));
    sessionProvider = (p == null || p.isEmpty) ? null : p;
    if (sessionProvider != null) kvSet(_providerKey, sessionProvider!);
  }

  /// 云端 user 对象里带 app_metadata.provider / providers，可反推登录方式。
  String? _providerFromUser(Map<String, dynamic> u) {
    final raw = u['raw'];
    final m = raw is Map ? raw : const {};
    final am = m['app_metadata'];
    if (am is Map) {
      final p = _normProvider((am['provider'] ?? '').toString());
      if (p != null) return p;
    }
    final provs = m['providers'];
    if (provs is List && provs.length == 1) {
      final p = _normProvider(provs.first.toString());
      if (p != null) return p;
    }
    if ((u['email'] ?? '').toString().isNotEmpty) return 'email';
    return null;
  }

  static String? _normProvider(String p) {
    final s = p.toLowerCase();
    if (s.contains('wechat') || s.contains('weixin')) return 'wechat';
    if (s.contains('workbuddy')) return 'workbuddy';
    if (s == 'email' || s == 'mail') return 'email';
    return null;
  }

  /// 演示通道：不建立云会话，仅浏览演示数据（登录页有明示入口）。
  void demoLogin() {
    bridge.login();
    demoMode = true;
    unread = 0; // 演示态不算真实登录，不展示假未读角标
    step = 'onboarding';
    notifyListeners();
  }

  // —— 账号绑定（三号归一）——

  static const _pendingLinkKey = 'qz_pending_link';

  /// 记录本次登录用的「身份」：同一个账号用不同方式登录过，就留下多条记录。
  /// 账号与安全页据此展示全部已绑定的登录方式，而不是只看当前这一种。
  Future<void> _recordIdentity() async {
    final uid = cloudUid;
    final provider = loginProvider;
    if (uid == null || uid.isEmpty || provider == null || provider.isEmpty) return;
    if (demoMode) return;
    final label = _identityLabel(provider);
    try {
      await CloudData.dbUpsert({
        'table': 'account_identities',
        'row': {
          'uid': uid,
          'provider': provider,
          if (label.isNotEmpty) 'label': label,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        'conflict': 'uid,provider',
      });
    } catch (_) {/* 记录失败不影响登录 */}
  }

  /// 身份的展示文案：邮箱尽量显示地址，第三方显示平台名。
  String _identityLabel(String provider) {
    if (provider == 'email') {
      final acct = cloudAccount ?? '';
      if (acct.contains('@')) return acct;
    }
    return providerLabel(provider);
  }

  /// 登录后解析账号组：当前身份是否为某主账号的绑定方式，并拉全组信息。
  Future<void> _resolveAccount() async {
    primaryUid = null;
    groupUids = [];
    identityRows = [];
    final uid = cloudUid;
    if (uid == null || uid.isEmpty || demoMode) return;
    final rows = <Map<String, dynamic>>[];
    String? primary;
    try {
      final asLinked = await CloudData.dbSelect({
        'table': 'account_links',
        'eq': {'linked_uid': uid},
        'single': true,
      });
      if (asLinked['data'] is Map) {
        final r = Map<String, dynamic>.from(asLinked['data'] as Map);
        primary = (r['primary_uid'] ?? '').toString();
        if (primary.isEmpty) primary = null;
        if (primary != null) rows.add(r);
      }
      if (primary != null) {
        // 组内其他绑定身份
        final siblings = await CloudData.dbSelect({
          'table': 'account_links',
          'eq': {'primary_uid': primary},
        });
        for (final e in (siblings['data'] as List? ?? [])) {
          rows.add(Map<String, dynamic>.from(e as Map));
        }
      } else {
        // 当前身份本身就是主账号：查名下绑定
        final mine = await CloudData.dbSelect({
          'table': 'account_links',
          'eq': {'primary_uid': uid},
        });
        for (final e in (mine['data'] as List? ?? [])) {
          rows.add(Map<String, dynamic>.from(e as Map));
        }
      }
    } catch (_) {}
    primaryUid = primary;
    groupUids = <String>{
      uid,
      if (primary != null) primary,
      ...rows.map((r) => (r['linked_uid'] ?? '').toString()),
    }.where((s) => s.isNotEmpty).toList();
    identityRows = rows;
    // 组内全部登录身份（同一 uid 可能用过多种方式）
    identities = [];
    if (groupUids.isNotEmpty) {
      try {
        final ir = await CloudData.dbSelect({
          'table': 'account_identities',
          'inList': {'col': 'uid', 'arr': groupUids},
        });
        for (final e in (ir['data'] as List? ?? [])) {
          identities.add(Map<String, dynamic>.from(e as Map));
        }
      } catch (_) {}
    }
    // 绑定方式登录时，对外展示统一用主账号资料昵称
    final pUid = primary ?? uid;
    if (pUid != uid) {
      try {
        final prof = await CloudData.dbSelect({
          'table': 'user_profiles',
          'eq': {'uid': pUid},
          'single': true,
        });
        final d = prof['data'];
        final nick = d is Map ? ((d['nickname'] ?? '')).toString() : '';
        if (nick.isNotEmpty) cloudName = nick;
      } catch (_) {}
    }
  }

  /// 把展示昵称同步为资料页真源（user_profiles.nickname）。
  /// OAuth/OTP 返回的 name 常是英文账号名（如 huweidong），而作品署名、
  /// 评论都取 appState.displayName；不在此处覆盖就会出现「作品中文、
  /// 自己英文」的分裂。绑定登录时以主账号资料为准。
  Future<void> _syncDisplayName() async {
    final uid = displayUid;
    if (uid == null || uid.isEmpty) return;
    try {
      final r = await CloudData.dbSelect({
        'table': 'user_profiles',
        'eq': {'uid': uid},
        'single': true,
      });
      final d = r['data'];
      final nick = d is Map ? (d['nickname'] ?? '').toString() : '';
      if (nick.isNotEmpty) cloudName = nick;
    } catch (_) {}
  }

  /// 设置页刷新绑定列表。
  Future<void> refreshIdentities() async {
    await _resolveAccount();
    notifyListeners();
  }

  /// 发起绑定：统一挂到主账号名下，用另一种登录方式完成一次验证后自动关联。
  /// 用绑定方式登录时也能继续绑定——目标主账号取 displayUid，不取当前身份。
  void startLinkAccount(String provider) {
    if (!authed || cloudUid == null || cloudUid!.isEmpty) {
      requireAuth('登录后即可绑定账号');
      return;
    }
    if (!cloudReady) {
      showToast('云服务未就绪，请刷新页面后重试');
      return;
    }
    final taken = identityRows
            .any((r) => (r['provider'] ?? '').toString() == provider) ||
        identities.any((r) => (r['provider'] ?? '').toString() == provider) ||
        loginProvider == provider;
    if (taken) {
      showToast('${providerLabel(provider)}已经绑定过，如需更换请先解绑');
      return;
    }
    final anchor = displayUid ?? cloudUid!;
    kvSet(_pendingLinkKey,
        jsonEncode({'primaryUid': anchor, 'provider': provider}));
    if (provider == 'email') {
      loginHint = '验证你的邮箱以完成绑定，绑定后可用邮箱登录同一账号';
      step = 'login';
      _stack.clear();
      notifyListeners();
    } else {
      // 微信 / WorkBuddy：跳授权页，回调后在 restoreCloudSession 里收尾
      CloudAuth.signInWithOAuth(provider);
    }
  }

  /// 登录成功后检查是否有待完成的绑定。返回 true 表示已处理完绑定并回到登录页。
  Future<bool> _maybeFinishLinking() async {
    final raw = kvGet(_pendingLinkKey);
    if (raw == null || raw.isEmpty) return false;
    kvRemove(_pendingLinkKey);
    Map<String, dynamic> m;
    try {
      m = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return false;
    }
    final primary = (m['primaryUid'] ?? '').toString();
    final provider = (m['provider'] ?? '').toString();
    final s = cloudUid ?? '';
    if (primary.isEmpty || s.isEmpty) return false;
    // 验证出来的就是当前这个身份：说明这种方式本来就是当前登录方式，无需绑定。
    // 顺手把「登录方式」记下来，修正老会话的兜底推断。
    if (s == primary) {
      if (provider.isNotEmpty) {
        sessionProvider = provider;
        kvSet(_providerKey, provider);
        showToast('${providerLabel(provider)}就是当前登录账号，已标记为当前登录方式');
        notifyListeners();
      }
      return false;
    }
    // 该身份已属于其他主账号：放弃绑定，按普通登录继续
    try {
      final dup = await CloudData.dbSelect({
        'table': 'account_links',
        'eq': {'linked_uid': s},
        'single': true,
      });
      if (dup['data'] is Map) {
        showToast('该账号已绑定其他主账号，已按独立账号登录');
        return false;
      }
    } catch (_) {}
    final label = provider == 'email'
        ? (cloudAccount ?? '邮箱')
        : providerLabel(provider);
    final ins = await CloudData.dbInsert({
      'table': 'account_links',
      'row': {
        'primary_uid': primary,
        'linked_uid': s,
        'provider': provider,
        'label': label,
      },
    });
    if (ins['error'] != null) {
      // 绑定没写成功：不能让用户以「另一个身份」继续用，否则看起来就像账号被换了。
      await CloudAuth.signOut();
      _resetSession();
      loginHint = '绑定没有成功，请重新登录后再试一次';
      showToast('绑定失败，已退出当前登录');
      notifyListeners();
      return true;
    }
    // 绑定记录以被绑定身份的会话写入，写完登出，用户重新登录即可任选方式
    await CloudAuth.signOut();
    loggedIn = false;
    guest = false;
    demoMode = false;
    loginHint = null;
    cloudName = null;
    cloudAccount = null;
    cloudUid = null;
    primaryUid = null;
    groupUids = [];
    identityRows = [];
    identities = [];
    sessionProvider = null;
    kvRemove(_providerKey);
    step = 'login';
    _stack.clear();
    showToast('绑定成功！现在可用任一绑定的方式登录');
    return true;
  }

  /// 清空会话态但保留提示语（用于绑定失败等异常收尾）。
  void _resetSession() {
    loggedIn = false;
    guest = false;
    demoMode = false;
    cloudName = null;
    cloudAccount = null;
    cloudUid = null;
    primaryUid = null;
    groupUids = [];
    identityRows = [];
    identities = [];
    sessionProvider = null;
    kvRemove(_providerKey);
    step = 'login';
    _stack.clear();
  }

  /// 解绑某个登录方式。
  /// 步骤：删绑定关系 → 删身份记录（「添加新的绑定」里才会重新出现）→
  /// 若解绑的正是主账号本体，把主账号锚点迁到当前登录身份，
  /// 否则会出现「列表里已经没有这个方式、用户 ID 却还是它」的矛盾。
  Future<void> unbindProvider({
    required String provider,
    required String uid,
    Map<String, dynamic>? linkRow,
  }) async {
    if (provider.isEmpty) {
      showToast('没有找到这项绑定记录');
      return;
    }
    // 当前会话正在用的这个账号不能解绑：解了自己就掉线，且无法再登回来。
    // 用 uid 判定而不是 provider——老会话拿不到登录方式，只靠 provider 会误判。
    if (uid.isNotEmpty && uid == (cloudUid ?? '')) {
      showToast('这是当前正在使用的账号，换一种方式登录后再解绑');
      return;
    }
    var removed = false;
    if (linkRow != null && linkRow['id'] != null) {
      final r =
          await CloudData.dbDelete({'table': 'account_links', 'id': linkRow['id']});
      if (r['error'] != null) {
        showToast('解绑失败：${_errText(r['error'])}');
        return;
      }
      removed = true;
    }
    if (uid.isNotEmpty) {
      final r = await CloudData.dbDelete({
        'table': 'account_identities',
        'match': {'uid': uid, 'provider': provider},
      });
      if (r['error'] != null) {
        if (!removed) {
          showToast('解绑失败：${_errText(r['error'])}');
          return;
        }
      } else {
        removed = true;
      }
    }
    if (!removed) {
      showToast('没有找到这项绑定记录');
      return;
    }
    // —— 解绑的是主账号本体：主账号锚点迁到当前登录身份 ——
    final anchor = primaryUid;
    final cur = cloudUid;
    if (anchor != null &&
        anchor == uid &&
        cur != null &&
        cur.isNotEmpty &&
        cur != anchor) {
      final rows = identityRows
          .where((r) => (r['primary_uid'] ?? '').toString() == anchor)
          .toList();
      // 先把其他绑定改挂到当前身份（此时组关系还成立，RLS 才放行），
      // 再删掉「当前身份指向自己」的那条自绑定记录。
      for (final r in rows) {
        final linked = (r['linked_uid'] ?? '').toString();
        if (linked.isEmpty || linked == cur || r['id'] == null) continue;
        await CloudData.dbUpdate({
          'table': 'account_links',
          'id': r['id'],
          'patch': {'primary_uid': cur},
        });
      }
      for (final r in rows) {
        if ((r['linked_uid'] ?? '').toString() != cur || r['id'] == null) continue;
        await CloudData.dbDelete({'table': 'account_links', 'id': r['id']});
      }
      primaryUid = cur;
      // 昵称与资料跟着新主账号走，否则会一直显示被解绑那个账号的昵称
      try {
        final prof = await CloudData.dbSelect({
          'table': 'user_profiles',
          'eq': {'uid': cur},
          'single': true,
        });
        final d = prof['data'];
        final nick = d is Map ? (d['nickname'] ?? '').toString() : '';
        if (nick.isNotEmpty) cloudName = nick;
      } catch (_) {}
    }
    await refreshIdentities();
    showToast('已解绑${providerLabel(provider)}');
  }

  String _errText(dynamic err) {
    if (err is Map) return (err['message'] ?? '').toString();
    return err?.toString() ?? '未知错误';
  }

  /// 游客浏览：不建会话、不写数据，只看首页/发现的公开内容。
  void browseAsGuest() {
    kvRemove(_pendingLinkKey);
    guest = true;
    demoMode = false;
    loggedIn = false;
    unread = 0;
    step = 'home';
    _stack
      ..clear()
      ..add(PageState('feed'));
    notifyListeners();
  }

  /// 未登录时拦截目标操作：记录提示并把登录页压栈（用户可返回原位置）。
  void _blockForLogin(String hint, [String? target]) {
    loginHint = hint;
    _pendingTab = target;
    _openLoginPage();
    notifyListeners();
  }

  /// 显式打开登录页（首页「登录」入口）。
  void openLogin([String? hint]) {
    if (authed) return;
    if (hint != null) loginHint = hint;
    _openLoginPage();
    notifyListeners();
  }

  /// 把登录页压入导航栈；已经在栈里则不重复压。
  void _openLoginPage() {
    if (_stack.any((p) => p.id == 'login')) return;
    _stackBeforeAuth = List<PageState>.from(_stack);
    _stack.add(PageState('login'));
  }

  /// 登录成功后收尾：回到触发登录的位置，或跳到原本想去的 Tab。
  void _restoreAfterAuth() {
    final pending = _pendingTab;
    _pendingTab = null;
    final back = _stackBeforeAuth;
    _stackBeforeAuth = [];
    if (back.isNotEmpty) {
      _stack
        ..clear()
        ..addAll(back.where((p) => p.id != 'login'));
    }
    if (_stack.isEmpty) _stack.add(PageState('feed'));
    if (pending != null && tabs.contains(pending)) {
      while (_stack.isNotEmpty && !tabs.contains(_stack.last.id)) {
        _stack.removeLast();
      }
      if (_stack.isEmpty || _stack.last.id != pending) {
        _stack.removeWhere((p) => tabs.contains(p.id));
        _stack.add(PageState(pending));
      }
    }
  }

  /// 写操作前的登录校验。返回 false 表示已被拦截（调用方直接 return）。
  bool requireAuth([String hint = '登录后即可使用该功能', String? target]) {
    if (authed) return true;
    // 桌面壳/手机上操作本机空间不需要云账号；没有原生桥的浏览器才强制登录。
    if (localBridgeAvailable && target != null && _localPages.contains(target)) {
      return true;
    }
    _blockForLogin(hint, target);
    return false;
  }

  void _refreshState() {
    final m = jsonDecode(bridge.state()) as Map<String, dynamic>;
    // 云端会话不由本地桩托管，别用桩的状态覆盖已经建立的登录态。
    if (m['loggedIn'] == true) loggedIn = true;
    final raw = (m['step'] as String?) ?? 'home';
    // 未登录不再停在登录页：直接进入游客首页，登录页按需压栈。
    step = (raw == 'login' && !authed) ? 'home' : raw;
    guest = !authed;
    incognito = m['incognito'] ?? false;
    interests = List<String>.from(m['interests'] ?? []);
    joinedEvents = List<String>.from(m['joinedEvents'] ?? []);
    publishedEvents = List<String>.from(m['publishedEvents'] ?? []);
    // 游客/演示态一律不展示假未读；只有真实云端登录后才读实际会话计数。
    unread = (authed && !guest && !demoMode) ? (m['unread'] ?? 0) : 0;
    if (inHome && _stack.isEmpty) _stack.add(PageState('feed'));
    notifyListeners();
  }

  void login() {
    bridge.login();
    step = 'onboarding';
    notifyListeners();
  }

  void finishOnboarding(List<String> picks) {
    bridge.onboarding(jsonEncode(picks));
    step = 'home';
    // 引导完成：回到触发登录前的位置，而不是把用户甩回首页
    _restoreAfterAuth();
    // 云端记录：做过一次兴趣引导，之后登录不再问
    if (cloudUid != null && cloudUid!.isNotEmpty) {
      CloudData.dbUpsert({
        'table': 'user_profiles',
        'row': {
          'uid': cloudUid,
          'interests': picks,
          'onboarded': true,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        'conflict': 'uid',
      });
    }
    _refreshState();
  }

  void logout() {
    bridge.logout();
    if (!_isDemoBridgeSession && cloudName != null) {
      CloudAuth.signOut();
    }
    kvRemove(_pendingLinkKey); // 中途退出登录时丢弃未完成的绑定流程
    cloudName = null;
    cloudAccount = null;
    cloudUid = null;
    primaryUid = null;
    groupUids = [];
    identityRows = [];
    identities = [];
    sessionProvider = null;
    kvRemove(_providerKey);
    demoMode = false;
    guest = true;
    loggedIn = false;
    loginHint = null;
    _stackBeforeAuth = [];
    _stack
      ..clear()
      ..add(PageState('feed'));
    step = 'home';
    notifyListeners();
  }

  /// 演示通道下 bridge 桩会报 loggedIn=true，仅当当前是云会话时才需要云端登出。
  bool get _isDemoBridgeSession => demoMode;

  // —— 导航 ——
  void goTab(String id) {
    // 底部导航里的「消息 / 我的」需要登录
    if (authPages.contains(id) && !requireAuth(_hintForTab(id), id)) return;
    // 回到某个主 Tab（清空当前 Tab 之上的子页面，再切到目标 Tab）
    while (_stack.isNotEmpty && !tabs.contains(_stack.last.id)) {
      _stack.removeLast();
    }
    if (_stack.isEmpty || _stack.last.id != id) {
      _stack.removeWhere((p) => tabs.contains(p.id));
      _stack.add(PageState(id));
    }
    notifyListeners();
  }

  String _hintForTab(String id) {
    switch (id) {
      case 'message':
        return '登录后查看消息与互动';
      case 'profile':
        return '登录后管理你的主页与内容';
      default:
        return '登录后即可使用该功能';
    }
  }

  void push(String id, [dynamic args]) {
    if (authPages.contains(id) && !requireAuth(_hintForTab(id), id)) return;
    _stack.add(PageState(id, args));
    notifyListeners();
  }

  void pop() {
    if (_stack.length > 1) {
      _stack.removeLast();
      notifyListeners();
    }
  }

  // —— toast ——
  void showToast(String msg) {
    _toast = msg;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 2), () {
      _toast = null;
      notifyListeners();
    });
    notifyListeners();
  }

  /// 从 Rust 内核重新拉取会话态（如报名后 joinedEvents 变化）。
  void refreshSession() => _refreshState();

  /// 页面主动触发界面刷新（如消息页清零未读角标）。
  void notifyChanged() => notifyListeners();

  // —— 会话派生信息 ——
  bool isJoined(String eventId) => false; // 由页面结合 bridge 判断
}

final AppState appState = AppState();
