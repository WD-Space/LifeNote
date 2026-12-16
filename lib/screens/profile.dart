import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_data.dart';
import '../cloud_repo.dart';
import '../config.dart';
import '../domain/entities.dart';
import '../local/local_bridge.dart' as lb;
import '../local/local_note_store.dart';
import '../local/outbox.dart';
import '../models.dart';
import '../theme.dart';
import '../users.dart';
import '../widgets/waterfall.dart';

/// 个人中心：资料头部、获赞/关注/粉丝统计、
/// 生活/网站/赞过/本机（壳内）Tab。云会话下读真实云端数据；演示模式走本地 mock。
/// 「本机」tab 是单机模式入口：不需要登录，管理存在本机磁盘的笔记。
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// 壳内才有单机能力（本机 tab）。
  bool get _hasLocal => lb.localBridgeAvailable;

  int _tab = 0;
  String? _selectedLocalChannelId;
  List<List<Note>> _tabNotes = [[], [], []];
  String _desc = '一个热爱生活的人';
  bool _cloud = false;
  int _likesReceived = 0;
  int _followingCount = 0;
  int _followersCount = 0;

  /// 游客/演示态不算真实登录：不展示假资料、假获赞和假粉丝。
  bool get _needLogin =>
      !appState.loggedIn || appState.guest || appState.demoMode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 本机笔记（映射成 Note 供瀑布流复用）。
  List<Note> get _localNotes => localNoteStore.notes
      .where(
        (n) =>
            _selectedLocalChannelId == null ||
            n.channelId == _selectedLocalChannelId,
      )
      .map((n) => LocalNoteStore.toNote(n, authorName: appState.displayName))
      .toList();

  String? _localBadge(Note n) {
    final raw = localNoteStore.byId(n.id);
    if (raw == null) return null;
    if (raw.pendingCloud) return '待发布';
    if (raw.cloudNoteId != null) return '已发布';
    return '仅本机';
  }

  Future<void> _load() async {
    // 本机笔记：无需登录，始终加载（单机模式核心）
    if (_hasLocal) {
      await localNoteStore.load();
    }
    if (_needLogin) {
      _cloud = false;
      _tabNotes = [[], [], []];
      _desc = '登录后查看你的主页';
      _likesReceived = 0;
      _followingCount = 0;
      _followersCount = 0;
      if (mounted) setState(() {});
      return;
    }
    if (CloudRepo.available) {
      _cloud = true;
      final all = await CloudRepo.feed();
      final uid = appState.cloudUid ?? '';
      final mine = all.where((n) => n.authorId == uid).toList();
      _likesReceived = mine.fold<int>(0, (sum, n) => sum + n.likes);
      // 生活 = 我发的图片/视频，网站 = 我发的网站（应用），赞过 = 我点过赞的
      _tabNotes = [
        mine.where((n) => !n.isApp).toList(),
        mine.where((n) => n.isApp).toList(),
        all.where((n) => n.liked).toList(),
      ];
      // 昵称与简介存在 user_profiles，登录后覆盖默认值
      try {
        final r = await CloudData.dbSelect({
          'table': 'user_profiles',
          'eq': {'uid': uid},
          'single': true,
        });
        final d = r['data'];
        if (d is Map) {
          final n = (d['nickname'] ?? '').toString();
          final b = (d['bio'] ?? '').toString();
          if (n.isNotEmpty) appState.cloudName = n;
          if (b.isNotEmpty) _desc = b;
        }
      } catch (_) {}
      // 关注 / 粉丝：按账号组从 follows 表实时统计
      try {
        final (f1, f2) = await CloudRepo.followCounts();
        _followingCount = f1;
        _followersCount = f2;
      } catch (_) {}
      if (mounted) setState(() {});
      return;
    }
    _cloud = false;
    final all = <Note>[];
    final seen = <String>{};
    for (final tab in ['discover', 'samecity', 'follow']) {
      try {
        final list = jsonDecode(bridge.feed(tab)) as List;
        for (final e in list) {
          final n = Note.fromJson(Map<String, dynamic>.from(e as Map));
          if (seen.add(n.id)) all.add(n);
        }
      } catch (_) {
        /* 单个 tab 失败不影响其余 */
      }
    }

    // 没有自己发布的笔记时，用全量 feed 前 4 篇兜底，避免空白页。
    final mine = all.where((n) => n.authorId == 'u_me').toList();
    final fallback = mine.isNotEmpty ? mine : all.take(4).toList();
    _tabNotes = [
      fallback.where((n) => !n.isApp).toList(),
      fallback.where((n) => n.isApp).toList(),
      all.where((n) => n.liked).toList(),
    ];

    try {
      final us = jsonDecode(bridge.users()) as List;
      for (final u in us) {
        if (u['id'] == 'u_me' && u['desc'] != null) _desc = u['desc'] as String;
      }
    } catch (_) {
      /* 使用默认简介 */
    }

    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final needLogin = _needLogin;
    Profile p = _cloud
        ? Profile(
            likes: _likesReceived,
            followers: _followersCount,
            following: _followingCount,
            notes: _tabNotes[0].length,
          )
        : const Profile(likes: 0, followers: 0, following: 0, notes: 0);
    if (!_cloud && !needLogin) {
      try {
        p = Profile.fromJson(
          Map<String, dynamic>.from(jsonDecode(bridge.profile()) as Map),
        );
      } catch (_) {}
    }

    final isLocalTab = _hasLocal && _tab == 3;
    final notes = _tab < _tabNotes.length ? _tabNotes[_tab] : <Note>[];
    final myName = needLogin
        ? '未登录'
        : (appState.cloudName != null && appState.cloudName!.isNotEmpty)
        ? appState.cloudName!
        : userName('u_me');
    final myChar = myName.isEmpty ? '我' : myName.substring(0, 1);
    final myGrad = _cloud
        ? CloudRepo.gradForSeed(appState.cloudUid ?? 'me')
        : userGrad('u_me');

    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 52,
        title: const Text(
          '我',
          style: TextStyle(
            fontSize: kFontLg,
            fontWeight: FontWeight.bold,
            color: kText,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: kText, size: 22),
            onPressed: () => appState.push('settings'),
          ),
          const SizedBox(width: kSpace1),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _header(myChar, myGrad, myName, needLogin),
          if (cloudSocialEnabled || !lb.localBridgeAvailable)
            _statBar(p)
          else
            _localStatBar(),
          const SizedBox(height: kSpace3),
          _tabBar(),
          AnimatedSwitcher(
            duration: kDurFast,
            switchInCurve: Curves.easeOut,
            child: KeyedSubtree(
              key: ValueKey(_tab),
              child: isLocalTab
                  ? _localTabBody()
                  : needLogin
                  ? QStateView(
                      status: QViewStatus.noAuth,
                      title: '登录后查看你的主页',
                      desc: '发布内容、获赞与粉丝数据登录后才会显示',
                      actionText: '去登录',
                      onAction: () => appState.push('login'),
                    )
                  : notes.isEmpty
                  ? _empty()
                  : Padding(
                      padding: const EdgeInsets.only(
                        top: kSpace2,
                        bottom: kSpace3,
                      ),
                      child: Waterfall(
                        notes: notes,
                        onOpen: (n) => appState.push('noteDetail', n.id),
                        onLike: _cloud ? _like : null,
                      ),
                    ),
            ),
          ),
          const SizedBox(height: kSpace8),
        ],
      ),
    );
  }

  // —— 资料头部：淡品牌光晕 + 描边头像，比纯白平铺更有层次 ——
  Widget _header(String char, String grad, String name, bool needLogin) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF1E9), Colors.white],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(kSpace4, kSpace5, kSpace4, kSpace5),
      child: Column(
        children: [
          Avatar(char, grad, size: 76, ring: true),
          const SizedBox(height: kSpace3),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: kFontXl,
              fontWeight: FontWeight.bold,
              color: kText,
            ),
          ),
          const SizedBox(height: kSpace1),
          Text(
            _desc,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: kFontXs, color: kSub, height: 1.5),
          ),
          const SizedBox(height: kSpace4),
          QGhostButton(
            needLogin ? '去登录' : '编辑资料',
            icon: needLogin ? Icons.login_outlined : Icons.edit_outlined,
            onTap: () => appState.push(needLogin ? 'login' : 'editProfile'),
          ),
        ],
      ),
    );
  }

  // —— 获赞 / 关注 / 粉丝：三列带竖分隔线 ——
  Widget _statBar(Profile p) {
    Widget cell(String v, String label) => Expanded(
      child: Column(
        children: [
          Text(
            v,
            style: const TextStyle(
              fontSize: kFontXl,
              fontWeight: FontWeight.bold,
              color: kText,
            ),
          ),
          const SizedBox(height: kSpace1),
          Text(
            label,
            style: const TextStyle(fontSize: kFontXs, color: kSub),
          ),
        ],
      ),
    );
    Widget sep() =>
        Container(width: 1, height: 26, color: const Color(0xFFEFEFEF));
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: kSpace4),
      child: Row(
        children: [
          cell('${p.likes}', '获赞'),
          sep(),
          cell('${p.following}', '关注'),
          sep(),
          cell('${p.followers}', '粉丝'),
        ],
      ),
    );
  }

  Widget _localStatBar() {
    final mediaCount = _localNotes.fold<int>(
      0,
      (sum, n) => sum + n.mediaPaths.length,
    );
    final labels = <(String, String)>[
      ('${_localNotes.length}', '内容'),
      (
        '${localNoteStore.notes.map((n) => n.tags).expand((e) => e).toSet().length}',
        '标签',
      ),
      ('$mediaCount', '媒体'),
    ];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: kSpace4),
      child: Row(
        children: labels
            .map(
              (e) => Expanded(
                child: Column(
                  children: [
                    Text(
                      e.$1,
                      style: const TextStyle(
                        fontSize: kFontXl,
                        fontWeight: FontWeight.bold,
                        color: kText,
                      ),
                    ),
                    const SizedBox(height: kSpace1),
                    Text(
                      e.$2,
                      style: const TextStyle(fontSize: kFontXs, color: kSub),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _tabBar() {
    final labels = !cloudSocialEnabled && _hasLocal
        ? ['本机空间 ${_localNotes.length}']
        : [
            '生活 ${_tabNotes.isNotEmpty ? _tabNotes[0].length : 0}',
            '网站 ${_tabNotes.length > 1 ? _tabNotes[1].length : 0}',
            '赞过 ${_tabNotes.length > 2 ? _tabNotes[2].length : 0}',
            if (_hasLocal) '本机 ${_localNotes.length}',
          ];
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          QSegmentTab(
            labels: labels,
            index: _tab.clamp(0, labels.length - 1),
            centered: false,
            onChanged: (i) {
              if (i == _tab) return;
              HapticFeedback.selectionClick();
              setState(() => _tab = i);
            },
          ),
          const SizedBox(height: kSpace2),
          const Divider(height: 0.6, thickness: 0.6, color: kLine),
        ],
      ),
    );
  }

  /// 本机 tab：发件箱横幅 + 本机笔记瀑布流（长按出管理菜单）。
  Widget _localTabBody() {
    final notes = _localNotes;
    final pending = outbox.pendingCount;
    final failed = outbox.failedCount;
    return Column(
      children: [
        if (pending > 0 || failed > 0) _outboxBanner(pending, failed),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            kSpace4,
            kSpace3,
            kSpace4,
            kSpace2,
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  '我的频道',
                  style: TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w700,
                    color: kText,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _createLocalChannel,
                icon: const Icon(Icons.add_rounded),
                label: const Text('新建'),
              ),
            ],
          ),
        ),
        if (localNoteStore.channels.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(kSpace4, 0, kSpace4, kSpace2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '创建主题频道，把自己的内容按主题收好。',
                style: TextStyle(fontSize: kFontXs, color: kSub),
              ),
            ),
          )
        else
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: kSpace4),
              children: localNoteStore.channels.map((c) {
                final count = localNoteStore.notes
                    .where((n) => n.channelId == c.id)
                    .length;
                return Padding(
                  padding: const EdgeInsets.only(right: kSpace2),
                  child: GestureDetector(
                    onLongPress: () => _editLocalChannel(c),
                    child: ChoiceChip(
                      selected: _selectedLocalChannelId == c.id,
                      onSelected: (selected) => setState(
                        () => _selectedLocalChannelId = selected ? c.id : null,
                      ),
                      avatar: const Icon(Icons.tag_rounded, size: 16),
                      label: Text('${c.name} · $count'),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        Expanded(
          child: notes.isEmpty
              ? QEmpty(
                  icon: Icons.computer_outlined,
                  title: '本机还没有内容',
                  desc: '发布时选「仅本机」或离线发布的内容都收在这里',
                  actionText: '去发布',
                  onAction: () => appState.push('publish'),
                  vertical: 56,
                )
              : SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: kSpace2,
                      bottom: kSpace3,
                    ),
                    child: Waterfall(
                      notes: notes,
                      onOpen: (n) => appState.push('noteDetail', n.id),
                      onLongPress: _localMenu,
                      badgeFor: _localBadge,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _createLocalChannel() async {
    await _editLocalChannel(null);
  }

  Future<void> _editLocalChannel(LibraryChannel? existing) async {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    nameController.text = existing?.name ?? '';
    descriptionController.text = existing?.description ?? '';
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? '新建私人频道' : '编辑私人频道'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: '频道名称'),
            ),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(labelText: '简介（可选）'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, nameController.text.trim().isNotEmpty),
            child: Text(existing == null ? '创建' : '保存'),
          ),
        ],
      ),
    );
    if (created != true || nameController.text.trim().isEmpty) return;
    final now = DateTime.now();
    final channel = LibraryChannel(
      id: existing?.id ?? 'ch_${now.microsecondsSinceEpoch}',
      name: nameController.text.trim(),
      description: descriptionController.text.trim(),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    final index = localNoteStore.channels.indexWhere((c) => c.id == channel.id);
    if (index < 0) {
      localNoteStore.channels.add(channel);
    } else {
      localNoteStore.channels[index] = channel;
    }
    await localNoteStore.flush();
    if (mounted) setState(() {});
  }

  Widget _outboxBanner(int pending, int failed) {
    return Container(
      margin: const EdgeInsets.fromLTRB(kSpace3, kSpace3, kSpace3, 0),
      padding: const EdgeInsets.symmetric(
        horizontal: kSpace3,
        vertical: kSpace2,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6EC),
        borderRadius: BorderRadius.circular(kRadiusMd),
        border: Border.all(color: kBrand.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          const Icon(Icons.mark_email_unread_outlined, size: 16, color: kBrand),
          const SizedBox(width: kSpace2),
          Expanded(
            child: Text(
              failed > 0
                  ? '$pending 条待发布 · $failed 条失败，稍后自动重试'
                  : '$pending 条待发布，联网后自动发布到广场',
              style: const TextStyle(fontSize: kFontXs, color: kText),
            ),
          ),
          QPressable(
            onTap: () async {
              // 手动重试：清空退避时间立即补传
              for (final e in outbox.entries) {
                e.nextAttemptAt = DateTime.fromMillisecondsSinceEpoch(0);
              }
              await outbox.processDue();
              if (mounted) setState(() {});
              appState.showToast('已尝试同步');
            },
            child: const Text(
              '立即同步',
              style: TextStyle(
                fontSize: kFontXs,
                color: kBrand,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 本机笔记长按菜单：发布到广场 / 删除。
  Future<void> _localMenu(Note n) async {
    final raw = localNoteStore.byId(n.id);
    if (raw == null) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadiusLg)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: kSpace3),
            if (raw.cloudNoteId == null)
              ListTile(
                leading: const Icon(Icons.public_rounded, color: kBrand),
                title: const Text('发布到广场'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _publishLocalToSquare(raw);
                },
              ),
            if (raw.cloudNoteId != null && raw.pendingCloud)
              ListTile(
                leading: const Icon(Icons.refresh_rounded, color: kBrand),
                title: const Text('重新同步到广场'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _publishLocalToSquare(raw);
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: kText),
              title: const Text('删除内容记录（保留本机媒体）'),
              onTap: () {
                Navigator.of(ctx).pop();
                _deleteLocal(raw);
              },
            ),
            const SizedBox(height: kSpace3),
          ],
        ),
      ),
    );
  }

  Future<void> _publishLocalToSquare(LocalNote raw) async {
    raw.pendingCloud = true;
    await localNoteStore.flush();
    await outbox.enqueue(raw.id);
    await outbox.processDue();
    if (!mounted) return;
    setState(() {});
    appState.showToast(raw.cloudNoteId != null ? '已发布到广场' : '已加入发件箱，联网后自动发布');
  }

  Future<void> _deleteLocal(LocalNote raw) async {
    await localNoteStore.remove(raw.id);
    await localNoteStore.flush();
    if (!mounted) return;
    setState(() {});
    appState.showToast('内容记录已删除，媒体原件已保留');
  }

  Future<void> _like(Note n) async {
    if (n.liked && _tab == 2) {
      // 赞过 tab 里取消赞后从列表移除
      final (likes, _) = await CloudRepo.setLike(int.parse(n.id), false);
      if (likes != null && mounted) {
        setState(() => _tabNotes[_tab].remove(n));
      }
      return;
    }
    final (likes, liked) = await CloudRepo.setLike(int.parse(n.id), !n.liked);
    if (likes != null && mounted) {
      setState(() {
        n.likes = likes;
        n.liked = liked;
      });
    }
  }

  Widget _empty() {
    final label = ['生活', '网站', '赞过'][_tab];
    return QEmpty(
      icon: [
        Icons.photo_library_outlined,
        Icons.public,
        Icons.favorite_border_rounded,
      ][_tab],
      title: _tab == 2 ? '还没有赞过内容' : '这里还没有$label',
      desc: _tab == 2
          ? '看到喜欢的内容，点一下爱心就会收在这里'
          : (_tab == 0 ? '记录生活里的一个瞬间吧' : '发布你的第一个网站吧'),
      actionText: _tab == 2 ? '去推荐逛逛' : '去发布',
      onAction: () {
        if (_tab == 2) {
          appState.goTab('feed');
        } else {
          // 网站 tab 直接带类型进发布页，省一次手动切换
          appState.push('publish', _tab == 1 ? 'app' : null);
        }
      },
      vertical: 56,
    );
  }
}
