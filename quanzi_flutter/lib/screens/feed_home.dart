import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_health.dart';
import '../cloud_repo.dart';
import '../config.dart';
import '../local/local_note_store.dart';
import '../local/outbox.dart' show localNoteStore;
import '../models.dart';
import '../theme.dart';
import 'channel.dart';
import '../widgets/waterfall.dart';

class FeedHome extends StatefulWidget {
  const FeedHome({super.key});
  @override
  State<FeedHome> createState() => _FeedHomeState();
}

class _FeedHomeState extends State<FeedHome> {
  int _tab = 1; // 0 频道（订阅源信息流）/ 1 推荐（小红书式瀑布流）
  List<Note> _notes = [];
  bool _loading = true;

  /// 关注/推荐可快速来回切；只有最后一次请求的结果允许写入。
  int _loadSeq = 0;
  double _scrollOffset = 0;
  bool get _useCloud => CloudRepo.readable;

  Future<void> _load() async {
    final seq = ++_loadSeq;
    if (!_loading && mounted) setState(() => _loading = true);
    if (_useCloud) {
      // 关注 tab：只看自己关注的人（未登录时由空状态引导登录）
      // 推荐 tab：全站内容按热度 + 新鲜度混排，与「发现」的应用集市区分开
      final notes = _tab == 0 && !appState.authed
          ? <Note>[]
          : await CloudRepo.feed(
              followingOnly: _tab == 0,
              recommended: _tab == 1,
            );
      if (seq != _loadSeq || !mounted) return;
      // 云端不可达（Origin 未授权 / 网络故障）时读回来是空的 —— 此时继续走本地数据，
      // 别停在「还没有内容」的空状态
      if (notes.isNotEmpty || !CloudHealth.unreachable) {
        if (mounted) {
          setState(() {
            _notes = notes;
            _loading = false;
          });
        }
        return;
      }
    }
    if (seq != _loadSeq || !mounted) return;
    // 离线 / 未登录：只看本机空间里的真实内容，不再回退到演示种子数据。
    _notes = localNoteStore.notes
        .map((n) => LocalNoteStore.toNote(n, authorName: appState.displayName))
        .toList()
      ..sort((a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0)
          .compareTo(a.createdAt?.millisecondsSinceEpoch ?? 0));
    // 云端不可达（Origin 未授权 / 网络故障）时已切到本地内容，明确告诉用户一次
    if (CloudHealth.unreachable && !appState.cloudFallbackNotified) {
      appState.cloudFallbackNotified = true;
      appState.showToast('未能连接社区服务，当前展示本地内容');
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _like(Note n) async {
    if (!appState.requireAuth('登录后即可点赞')) return;
    if (!_useCloud) {
      try {
        final r = jsonDecode(bridge.toggleLike(n.id));
        n.likes = r['likes'] ?? n.likes;
        n.liked = r['liked'] ?? n.liked;
        setState(() {});
      } catch (_) {}
      return;
    }
    final want = !n.liked;
    final (likes, _) = await CloudRepo.setLike(int.parse(n.id), want);
    if (likes != null && mounted) {
      setState(() {
        n.likes = likes;
        n.liked = want;
      });
    }
  }

  void _switchTab(int i) {
    if (i == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _tab = i;
      // 保留旧列表，只切 loading；新数据回来后由 _load 原子替换。
      _loading = true;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 50,
        centerTitle: true,
        title: QSegmentTab(
          labels: const ['频道', '推荐'],
          index: _tab,
          onChanged: _switchTab,
        ),
        actions: [
          if (!appState.authed)
            QPressable(
              onTap: () => appState.openLogin('登录后可以点赞、评论、发布内容'),
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: kSpace4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: kBrandSoft,
                  borderRadius: BorderRadius.circular(kRadiusLg),
                ),
                child: const Text(
                  '登录',
                  style: TextStyle(
                    color: kBrandDeep,
                    fontSize: kFontSm,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.search_rounded, color: kText, size: 24),
            onPressed: () => appState.push('search'),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(kSpace4, 0, kSpace4, kSpace3),
            child: QPressable(
              onTap: () => appState.push('search'),
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: kSpace3),
                decoration: BoxDecoration(
                  color: kField,
                  borderRadius: BorderRadius.circular(kInputRadius + 5),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.search, size: 18, color: kSub),
                    SizedBox(width: kSpace2),
                    Expanded(
                      child: Text(
                        '搜索笔记、用户、话题',
                        style: TextStyle(fontSize: kFontSm, color: kSub),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: AnimatedSwitcher(
        duration: kDurFast,
        switchInCurve: Curves.easeOut,
        child: KeyedSubtree(key: ValueKey(_tab), child: _body()),
      ),
    );
  }

  Widget _body() {
    // 频道 tab：先展示频道目录，点进后再看完整消息流。
    if (_tab == 0 && cloudSocialEnabled) return const ChannelScreen();
    if (_tab == 0 && !cloudSocialEnabled) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(kSpace3, kSpace2, kSpace3, kSpace6),
        child: ChannelDirectory(channels: _localChannels()),
      );
    }
    if (_loading && _notes.isEmpty) return const QSkeletonFeed();
    if (_notes.isEmpty) return _emptyState();
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollUpdateNotification) {
          final offset = n.metrics.pixels;
          // 按 240px 粒度刷新可视区，避免每像素 setState 造成额外抖动。
          if ((offset - _scrollOffset).abs() >= 240) {
            setState(() => _scrollOffset = offset);
          }
        }
        return false;
      },
      child: RefreshIndicator(
        color: kBrand,
        onRefresh: () async {
          await _load();
        },
        child: SingleChildScrollView(
          key: const PageStorageKey('feed_home_scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: kSpace2, bottom: kSpace4),
          child: Column(
            children: [
              Waterfall(
                notes: _notes,
                onOpen: (n) => appState.push('noteDetail', n.id),
                onLike: _like,
                scrollOffset: _scrollOffset,
              ),
              if (_notes.length >= 6) _endHint(),
            ],
          ),
        ),
      ),
    );
  }

  /// 本机频道首页同样只显示目录；进入目录项后才进入 Telegram 式消息流。
  List<Channel> _localChannels() {
    final byId = <String, List<LocalNote>>{};
    for (final note in localNoteStore.notes) {
      byId.putIfAbsent(note.channelId ?? 'local-default', () => []).add(note);
    }
    final names = {
      for (final channel in localNoteStore.channels) channel.id: channel.name,
    };
    final channels = byId.entries.map((entry) {
      final localNotes = entry.value
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final notes = localNotes
          .map(
            (note) =>
                LocalNoteStore.toNote(note, authorName: appState.displayName),
          )
          .toList();
      final name = names[entry.key] ?? '本机内容';
      return Channel(
        authorId: entry.key,
        name: name,
        avatar: name.isEmpty ? '频' : name.substring(0, 1),
        grad: '',
        notes: notes,
        subscribers: 0,
      );
    }).toList();
    channels.sort(
      (a, b) => (b.notes.first.createdAt?.millisecondsSinceEpoch ?? 0)
          .compareTo(a.notes.first.createdAt?.millisecondsSinceEpoch ?? 0),
    );
    return channels;
  }

  /// 瀑布流尾部收束：避免列表结束后一整片没有交代的空白。
  Widget _endHint() => const Padding(
    padding: EdgeInsets.only(top: kSpace5, bottom: kSpace1),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(width: 22, height: 1, child: ColoredBox(color: kLine)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: kSpace3),
          child: Text(
            '已经到底啦',
            style: TextStyle(fontSize: kFontXs, color: kSub),
          ),
        ),
        SizedBox(width: 22, height: 1, child: ColoredBox(color: kLine)),
      ],
    ),
  );

  /// 空状态：关注 tab 走登录引导 / 空关注引导，其它走发布引导。
  Widget _emptyState() {
    if (_tab == 0) {
      final needLogin = !appState.authed;
      return Center(
        child: SingleChildScrollView(
          child: QEmpty(
            icon: needLogin
                ? Icons.lock_outline_rounded
                : Icons.people_outline_rounded,
            title: needLogin ? '登录后查看关注的人' : '还没有关注任何人',
            desc: needLogin ? '登录后，你关注的人发布的内容会出现在这里' : '去「推荐」逛逛，关注感兴趣的人',
            actionText: needLogin ? '去登录' : '去推荐',
            onAction: () {
              if (needLogin) {
                appState.requireAuth('登录后查看关注的人');
              } else {
                _switchTab(1);
              }
            },
            vertical: 40,
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: QEmpty(
          icon: Icons.auto_awesome_outlined,
          title: '还没有内容',
          desc: '点底部的 + ，发布你的第一条内容吧',
          actionText: appState.authed ? '去发布' : '去登录',
          onAction: () {
            if (appState.authed) {
              appState.push('publish');
              return;
            }
            appState.requireAuth('登录后即可发布', 'publish');
          },
          vertical: 40,
        ),
      ),
    );
  }
}
