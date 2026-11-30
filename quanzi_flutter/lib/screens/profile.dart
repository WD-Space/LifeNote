import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_data.dart';
import '../cloud_repo.dart';
import '../models.dart';
import '../review_service.dart';
import '../theme.dart';
import '../users.dart';
import '../widgets/waterfall.dart';

/// 个人中心：资料头部、获赞/关注/粉丝统计、
/// 生活/网站/赞过三个 Tab。云会话下读真实云端数据；演示模式走本地 mock。
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _tab = 0;
  List<List<Note>> _tabNotes = [[], [], []];
  String _desc = '一个热爱生活的人';
  bool _cloud = false;
  int _likesReceived = 0;
  bool _isAdmin = false;
  int _followingCount = 0;
  int _followersCount = 0;

  /// 游客/演示态不算真实登录：不展示假资料、假获赞和假粉丝。
  bool get _needLogin =>
      !appState.loggedIn || appState.guest || appState.demoMode;

  @override
  void initState() {
    super.initState();
    _load();
    _checkAdmin();
  }

  Future<void> _checkAdmin() async {
    try {
      final ok = await ReviewService.isCurrentUserAdmin();
      if (ok && mounted) setState(() => _isAdmin = true);
    } catch (_) {}
  }

  Future<void> _load() async {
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

    final notes = _tabNotes[_tab];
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
          _statBar(p),
          const SizedBox(height: kSpace3),
          _tabBar(),
          AnimatedSwitcher(
            duration: kDurFast,
            switchInCurve: Curves.easeOut,
            child: KeyedSubtree(
              key: ValueKey(_tab),
              child: needLogin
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
                          top: kSpace2, bottom: kSpace3),
                      child: Waterfall(
                        notes: notes,
                        onOpen: (n) => appState.push('noteDetail', n.id),
                        onLike: _cloud ? _like : null,
                      ),
                    ),
            ),
          ),
          if (_isAdmin) ...[
            const SizedBox(height: kSpace3),
            QCard(
              margin: const EdgeInsets.symmetric(horizontal: kSpace4),
              padding: EdgeInsets.zero,
              child: QListTile(
                icon: Icons.admin_panel_settings_outlined,
                title: '管理后台',
                divider: false,
                onTap: () => appState.push('admin'),
              ),
            ),
          ],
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
          Text(label, style: const TextStyle(fontSize: kFontXs, color: kSub)),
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

  Widget _tabBar() {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          QSegmentTab(
            labels: [
              '生活 ${_tabNotes[0].length}',
              '网站 ${_tabNotes[1].length}',
              '赞过 ${_tabNotes[2].length}',
            ],
            index: _tab,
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
