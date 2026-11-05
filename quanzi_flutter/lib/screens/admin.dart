import 'package:flutter/material.dart';
import '../app_state.dart';
import '../cloud_data.dart';
import '../review_service.dart';
import '../site_guard.dart';
import '../theme.dart';
import '../widgets/q_dialog.dart';

/// 管理后台：内容审核（人工 + AI 复审）、AI 托管配置、站点域名白名单、数据概览。
/// 仅 admin_uids 中的用户可进入（我的页面隐藏入口 → 这里二次校验）。
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  bool _checking = true;
  bool _isAdmin = false;

  // 审核 tab
  String _filter = 'pending';
  List<Map<String, dynamic>> _rows = [];
  bool _loadingRows = false;

  // 设置 tab
  ReviewSettings _settings = ReviewSettings();
  bool _settingsLoaded = false;
  List<Map<String, dynamic>> _models = [];
  bool _saving = false;
  final _promptCtl = TextEditingController();
  final _uidsCtl = TextEditingController();

  // 站点白名单 tab
  bool _siteEnabled = true;
  bool _siteLoaded = false;
  bool _siteSaving = false;
  final _siteHostsCtl = TextEditingController();

  // 概览 tab
  int _nApproved = 0, _nPending = 0, _nRejected = 0, _nUsers = 0, _nComments = 0;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _init();
  }

  @override
  void dispose() {
    _tab.dispose();
    _promptCtl.dispose();
    _uidsCtl.dispose();
    _siteHostsCtl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    _isAdmin = await ReviewService.isCurrentUserAdmin();
    _checking = false;
    if (_isAdmin) await _loadAll();
    if (mounted) setState(() {});
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadRows(), _loadSettings(), _loadStats(), _loadSite()]);
  }

  // —— 内容审核 ——
  Future<void> _loadRows() async {
    setState(() => _loadingRows = true);
    final res = await CloudData.dbSelect({
      'table': 'notes',
      'order': 'created_at',
      'asc': false,
      'limit': 100,
    });
    var rows = <Map<String, dynamic>>[];
    if (res['error'] == null) {
      rows = (res['data'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }
    if (_filter != 'all') {
      rows = rows.where((r) => (r['status'] ?? '') == _filter).toList();
    }
    _rows = rows;
    _loadingRows = false;
    if (mounted) setState(() {});
  }

  Future<void> _decide(Map<String, dynamic> row, bool pass) async {
    String? reason;
    if (!pass) {
      reason = await _askReason('拒绝理由');
      if (reason == null) return; // 取消
    }
    final ok = await ReviewService.manualReview(
        row['id'] as int, pass,
        reason: reason);
    appState.showToast(ok
        ? (pass ? '已通过' : '已拒绝')
        : '操作失败（仅管理员）');
    await _loadRows();
  }

  Future<void> _aiRecheck(Map<String, dynamic> row) async {
    appState.showToast('AI 复审中…');
    final s = await ReviewService.getSettings();
    final (verdict, reason) = await ReviewService.aiReview(
        (row['title'] ?? '').toString(),
        (row['content'] ?? '').toString(),
        s);
    if (verdict == null) {
      appState.showToast('AI 复审失败：$reason');
      return;
    }
    await ReviewService.applyDecision(row['id'] as int, verdict,
        reason: reason, by: 'ai');
    appState.showToast(verdict == 'pass' ? 'AI 判定：通过' : 'AI 判定：拒绝（$reason）');
    await _loadRows();
  }

  Future<String?> _askReason(String title) async {
    return qPrompt(
      context,
      title: title,
      message: '理由会展示给作者，尽量写清楚具体问题',
      hint: '例如：封面图与内容无关',
      confirmText: '提交',
      maxLines: 3,
    );
  }

  // —— 设置 ——
  Future<void> _loadSettings() async {
    _settings = await ReviewService.getSettings();
    _promptCtl.text = _settings.aiPrompt;
    _uidsCtl.text = _settings.adminUids.join(',');
    _settingsLoaded = true;
    if (mounted) setState(() {});
    // 模型目录异步拉
    final m = await CloudData.llmModels();
    if (m['error'] == null && m['data'] is List) {
      _models = (m['data'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (mounted) setState(() {});
    }
  }

  Future<void> _saveSettings() async {
    setState(() => _saving = true);
    _settings.aiPrompt = _promptCtl.text.trim().isEmpty
        ? ReviewSettings().aiPrompt
        : _promptCtl.text.trim();
    _settings.adminUids = _uidsCtl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final ok = await ReviewService.saveSettings(_settings);
    _saving = false;
    appState.showToast(ok ? '设置已保存' : '保存失败（仅管理员可改）');
    if (mounted) setState(() {});
  }

  // —— 概览 ——
  Future<void> _loadStats() async {
    final res = await CloudData.dbSelect({
      'table': 'notes',
      'columns': 'status,id',
      'limit': 1000,
    });
    final cmts = await CloudData.dbSelect({
      'table': 'comments',
      'columns': 'id',
      'limit': 1000,
    });
    final users = await CloudData.dbSelect({
      'table': 'user_profiles',
      'columns': 'uid',
      'limit': 1000,
    });
    _nApproved = _nPending = _nRejected = 0;
    if (res['error'] == null) {
      for (final e in (res['data'] as List? ?? [])) {
        final s = (e as Map)['status']?.toString() ?? 'approved';
        if (s == 'approved') _nApproved++;
        if (s == 'pending') _nPending++;
        if (s == 'rejected') _nRejected++;
      }
    }
    _nComments =
        cmts['error'] == null ? (cmts['data'] as List? ?? []).length : 0;
    _nUsers =
        users['error'] == null ? (users['data'] as List? ?? []).length : 0;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return Scaffold(
        backgroundColor: kBg,
        appBar: _appBar('管理后台'),
        body: const Center(
            child: CircularProgressIndicator(strokeWidth: 2, color: kBrand)),
      );
    }
    if (!_isAdmin) {
      return Scaffold(
        backgroundColor: kBg,
        appBar: _appBar('管理后台'),
        body: const Center(
          child: Text('你没有管理员权限',
              style: TextStyle(color: kSub, fontSize: kFontBody)),
        ),
      );
    }
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: kBg,
        appBar: _appBar('管理后台'),
        body: Column(
          children: [
            Container(
              color: Colors.white,
              child: TabBar(
                controller: _tab,
                labelColor: kBrand,
                unselectedLabelColor: kSub,
                indicatorColor: kBrand,
                labelStyle: const TextStyle(
                    fontSize: kFontBody, fontWeight: FontWeight.bold),
                tabs: const [
                  Tab(text: '内容审核'),
                  Tab(text: '审核设置'),
                  Tab(text: '站点域名'),
                  Tab(text: '数据概览'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: [
                  _reviewTab(),
                  _settingsTab(),
                  _siteTab(),
                  _statsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  AppBar _appBar(String title) => AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        centerTitle: true,
        // 自定义页面栈：必须显式 pop，自动 leading 走 Navigator 无效
        leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: kText),
            onPressed: () => appState.pop()),
        title: Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: kText, fontSize: kFontLg)),
      );

  // ================= 内容审核 =================
  Widget _reviewTab() {
    return Column(
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _filterChip('待审核', 'pending'),
              const SizedBox(width: 8),
              _filterChip('未通过', 'rejected'),
              const SizedBox(width: 8),
              _filterChip('已通过', 'approved'),
              const SizedBox(width: 8),
              _filterChip('全部', 'all'),
            ],
          ),
        ),
        Expanded(
          child: _loadingRows
              ? const Center(
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: kBrand))
              : _rows.isEmpty
                  ? const Center(
                      child: Text('这里没有内容',
                          style: TextStyle(color: kSub, fontSize: kFontSm)))
                  : RefreshIndicator(
                      color: kBrand,
                      onRefresh: _loadRows,
                      child: ListView.separated(
                        itemCount: _rows.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: kLine),
                        itemBuilder: (_, i) => _rowItem(_rows[i]),
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _filterChip(String label, String key) {
    final on = _filter == key;
    return GestureDetector(
      onTap: () {
        _filter = key;
        _loadRows();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: on ? kBrand : Colors.white,
          borderRadius: BorderRadius.circular(kRadiusMd),
          border: Border.all(color: on ? kBrand : kLine),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: kFontXs,
                color: on ? Colors.white : kSub,
                fontWeight: on ? FontWeight.bold : FontWeight.normal)),
      ),
    );
  }

  Widget _rowItem(Map<String, dynamic> r) {
    final status = (r['status'] ?? '').toString();
    final kind = (r['kind'] ?? 'image_text').toString();
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _kindIcon(kind),
              const SizedBox(width: 6),
              Expanded(
                child: Text((r['title'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: kFontBody,
                        color: kText)),
              ),
              _statusBadge(status),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '作者：${(r['owner_name'] ?? '').toString().isEmpty ? (r['owner_id'] ?? '').toString() : r['owner_name']}'
            '  ·  ${(r['created_at'] ?? '').toString().replaceFirst('T', ' ').split('.').first}',
            style: const TextStyle(fontSize: kFontXs, color: kSub),
          ),
          if ((r['content'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text((r['content']).toString(),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: kFontXs, color: Color(0xFF555555))),
          ],
          if ((r['review_note'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('审核备注：${r['review_note']}（${r['reviewed_by'] ?? ''}）',
                style: TextStyle(
                    fontSize: kFontXs,
                    color: status == 'rejected'
                        ? const Color(0xFFE02020)
                        : kSub)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _actionBtn('通过', Colors.green, () => _decide(r, true)),
              const SizedBox(width: 8),
              _actionBtn('拒绝', const Color(0xFFE02020), () => _decide(r, false)),
              const SizedBox(width: 8),
              _actionBtn('AI 复审', const Color(0xFF576B95), () => _aiRecheck(r)),
              const Spacer(),
              GestureDetector(
                onTap: () => appState.push('noteDetail', r['id'].toString()),
                child: const Text('查看详情 →',
                    style: TextStyle(fontSize: kFontXs, color: kSub)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kindIcon(String kind) => Text(
      kind == 'app' ? '🚀' : (kind == 'video' ? '🎬' : '📝'),
      style: const TextStyle(fontSize: kFontBody));

  Widget _statusBadge(String status) {
    final map = {
      'pending': ('待审核', Color(0xFFFF8F1F)),
      'approved': ('已通过', Color(0xFF00B578)),
      'rejected': ('未通过', Color(0xFFE02020)),
    };
    final e = map[status] ?? ('未知', kSub);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
          color: e.$2.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(kRadiusXs)),
      child: Text(e.$1,
          style: TextStyle(fontSize: kFontXs, color: e.$2,
              fontWeight: FontWeight.bold)),
    );
  }

  Widget _actionBtn(String label, Color color, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: color.withValues(alpha: 0.4))),
          child: Text(label,
              style: TextStyle(
                  fontSize: kFontXs, color: color, fontWeight: FontWeight.bold)),
        ),
      );

  // ================= 审核设置 =================
  Widget _settingsTab() {
    if (!_settingsLoaded) {
      return const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: kBrand));
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _card('AI 托管审核', Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('开启后发布/编辑自动交给 AI 审核',
                      style: TextStyle(fontSize: kFontSm, color: kText)),
                ),
                Switch(
                  value: _settings.aiEnabled,
                  activeThumbColor: kBrand,
                  onChanged: (v) => setState(() => _settings.aiEnabled = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('审核模型',
                style: TextStyle(fontSize: kFontXs, color: kSub)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                  border: Border.all(color: kLine),
                  borderRadius: BorderRadius.circular(kRadiusXs)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _models.any((m) => m['id'] == _settings.aiModel)
                      ? _settings.aiModel
                      : null,
                  isExpanded: true,
                  hint: Text(_settings.aiModel,
                      style: const TextStyle(fontSize: kFontSm)),
                  items: _models
                      .map((m) => DropdownMenuItem(
                            value: (m['id'] ?? '').toString(),
                            child: Text((m['name'] ?? m['id'] ?? '').toString(),
                                style: const TextStyle(fontSize: kFontSm)),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _settings.aiModel = v);
                    }
                  },
                ),
              ),
            ),
          ],
        )),
        const SizedBox(height: 12),
        _card('审核标准（AI 提示词）', Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _promptCtl,
              maxLines: 6,
              style: const TextStyle(fontSize: kFontXs),
              decoration: InputDecoration(
                hintText: '描述审核规则，AI 会按此判定内容是否违规…',
                hintStyle: const TextStyle(fontSize: kFontXs, color: kSub),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadiusXs)),
              ),
            ),
          ],
        )),
        const SizedBox(height: 12),
        _card('管理员账号（uid，逗号分隔）', Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _uidsCtl,
              maxLines: 2,
              style: const TextStyle(fontSize: kFontXs),
              decoration: InputDecoration(
                hintText: '拥有后台权限的用户 id',
                hintStyle: const TextStyle(fontSize: kFontXs, color: kSub),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadiusXs)),
              ),
            ),
          ],
        )),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: kBrand,
              padding: const EdgeInsets.symmetric(vertical: 13)),
          onPressed: _saving ? null : _saveSettings,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Text('保存设置',
                  style: TextStyle(fontSize: kFontMd, color: Colors.white)),
        ),
      ],
    );
  }

  // —— 站点域名白名单 ——
  List<String> _parseHosts(String raw) => raw
      .split(RegExp(r'[\n,;，；]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Future<void> _loadSite() async {
    await SiteGuard.instance.load();
    _siteEnabled = SiteGuard.instance.enabled;
    _siteHostsCtl.text = SiteGuard.instance.allowlist.join('\n');
    _siteLoaded = true;
    if (mounted) setState(() {});
  }

  /// 当前域名是否会被新配置拦在门外（管理员自锁风险预检）。
  bool _currentBlockedBy(bool enabled, List<String> hosts) {
    final current = SiteGuard.currentHost;
    if (!enabled || current.isEmpty) return false;
    if (SiteGuard.isLocalHost(current)) return false;
    if (hosts.isEmpty) return false;
    return !SiteGuard.isAllowedHost(current, hosts);
  }

  Future<void> _saveSite() async {
    final hosts = _parseHosts(_siteHostsCtl.text);
    if (_currentBlockedBy(_siteEnabled, hosts)) {
      final ok = await qConfirm(
        context,
        title: '当前域名将被拦截',
        message:
            '「${SiteGuard.currentHost}」不在新名单里，保存后本机将无法访问本站。确定继续？',
        confirmText: '仍然保存',
        danger: true,
        icon: Icons.warning_amber_rounded,
      );
      if (!ok) return;
    }
    setState(() => _siteSaving = true);
    final ok = await SiteGuard.save(enabled: _siteEnabled, hosts: hosts);
    _siteSaving = false;
    appState.showToast(ok ? '白名单已保存，即时生效' : '保存失败（仅管理员可改）');
    if (mounted) setState(() {});
  }

  Widget _siteTab() {
    if (!_siteLoaded) {
      return const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: kBrand));
    }
    final current = SiteGuard.currentHost;
    final blocked = _currentBlockedBy(_siteEnabled, _parseHosts(_siteHostsCtl.text));
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _card('域名白名单', Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('开启后，只有名单内的域名可以访问本站',
                      style: TextStyle(fontSize: kFontSm, color: kText)),
                ),
                Switch(
                  value: _siteEnabled,
                  activeThumbColor: kBrand,
                  onChanged: (v) => setState(() => _siteEnabled = v),
                ),
              ],
            ),
            const SizedBox(height: kSpace2),
            const Text('放行域名（每行一个）',
                style: TextStyle(fontSize: kFontXs, color: kSub)),
            const SizedBox(height: 6),
            TextField(
              controller: _siteHostsCtl,
              maxLines: 6,
              minLines: 4,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: kFontXs, height: 1.6),
              decoration: InputDecoration(
                hintText: 'quanzi-community.app.workbuddy.host\n*.example.com',
                hintStyle: const TextStyle(fontSize: kFontXs, color: kSub),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(kRadiusXs)),
              ),
            ),
            const SizedBox(height: kSpace2),
            const Text(
              '支持 *.example.com 通配；名单为空表示不限制；本地开发地址（localhost）始终放行。',
              style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.6),
            ),
          ],
        )),
        const SizedBox(height: kSpace3),
        _card('当前访问', Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('访问域名',
                    style: TextStyle(fontSize: kFontSm, color: kSub)),
                const Spacer(),
                Text(
                  current.isEmpty ? '非 Web 环境' : current,
                  style: const TextStyle(
                      fontSize: kFontSm,
                      fontWeight: FontWeight.w600,
                      color: kText),
                ),
              ],
            ),
            const SizedBox(height: kSpace2),
            Row(
              children: [
                const Text('当前状态',
                    style: TextStyle(fontSize: kFontSm, color: kSub)),
                const Spacer(),
                Text(
                  blocked ? '保存后会被拦截' : '可正常访问',
                  style: TextStyle(
                    fontSize: kFontSm,
                    fontWeight: FontWeight.w600,
                    color: blocked ? kBrand2 : kSub,
                  ),
                ),
              ],
            ),
          ],
        )),
        const SizedBox(height: kSpace4),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: kBrand,
              padding: const EdgeInsets.symmetric(vertical: 13)),
          onPressed: _siteSaving ? null : _saveSite,
          child: _siteSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Text('保存白名单',
                  style: TextStyle(fontSize: kFontMd, color: Colors.white)),
        ),
      ],
    );
  }

  Widget _card(String title, Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(kRadiusXs)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: kFontBody, fontWeight: FontWeight.bold, color: kText)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );

  // ================= 数据概览 =================
  Widget _statsTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(children: [
          _statCard('已通过', _nApproved, const Color(0xFF00B578)),
          const SizedBox(width: 10),
          _statCard('待审核', _nPending, const Color(0xFFFF8F1F)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _statCard('未通过', _nRejected, const Color(0xFFE02020)),
          const SizedBox(width: 10),
          _statCard('注册用户', _nUsers, const Color(0xFF576B95)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          _statCard('评论总数', _nComments, const Color(0xFF722ED1)),
          const SizedBox(width: 10),
          _statCard('合计', _nApproved + _nPending + _nRejected, kBrand),
        ]),
      ],
    );
  }

  Widget _statCard(String label, int v, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(kRadiusXs)),
          child: Column(
            children: [
              Text('$v',
                  style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: color)),
              const SizedBox(height: 4),
              Text(label,
                  style: const TextStyle(fontSize: kFontXs, color: kSub)),
            ],
          ),
        ),
      );
}
