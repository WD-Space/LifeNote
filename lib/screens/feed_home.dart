/// 内容页：本机空间的笔记瀑布流。频道在独立 Tab，家庭空间在连接页浏览。
library;

import 'package:flutter/material.dart';
import '../app_state.dart';
import '../local/local_note_store.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/space_chip.dart';
import '../widgets/waterfall.dart';

class FeedHome extends StatefulWidget {
  const FeedHome({super.key});
  @override
  State<FeedHome> createState() => _FeedHomeState();
}

class _FeedHomeState extends State<FeedHome> {
  List<Note> _notes = [];
  bool _loading = true;
  double _scrollOffset = 0;

  Future<void> _load() async {
    if (!_loading && mounted) setState(() => _loading = true);
    _notes = localNoteStore.notes
        .where((n) => !n.archived && !n.pendingLan)
        .map((n) => LocalNoteStore.toNote(n, authorName: appState.displayName))
        .toList()
      ..sort((a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0)
          .compareTo(a.createdAt?.millisecondsSinceEpoch ?? 0));
    if (mounted) setState(() => _loading = false);
  }

  @override
  void initState() {
    super.initState();
    appState.libraryRevision.addListener(_onLibraryChanged);
    _load();
  }

  void _onLibraryChanged() => _load();

  @override
  void dispose() {
    appState.libraryRevision.removeListener(_onLibraryChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 50,
        centerTitle: true,
        title: const SpaceChip(),
        actions: [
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
                        '搜索本机内容、话题',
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
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _notes.isEmpty) return const QSkeletonFeed();
    if (_notes.isEmpty) return _emptyState();
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollUpdateNotification) {
          final offset = n.metrics.pixels;
          if ((offset - _scrollOffset).abs() >= 240) {
            setState(() => _scrollOffset = offset);
          }
        }
        return false;
      },
      child: RefreshIndicator(
        color: kBrand,
        onRefresh: _load,
        child: SingleChildScrollView(
          key: const PageStorageKey('feed_home_scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: kSpace2, bottom: kSpace4),
          child: Column(
            children: [
              Waterfall(
                notes: _notes,
                onOpen: (n) => appState.push('noteDetail', n.id),
                scrollOffset: _scrollOffset,
              ),
              if (_notes.length >= 6) _endHint(),
            ],
          ),
        ),
      ),
    );
  }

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

  Widget _emptyState() => Center(
    child: SingleChildScrollView(
      child: QEmpty(
        icon: Icons.auto_awesome_outlined,
        title: '还没有内容',
        desc: '点底部的 + ，发布你的第一条内容吧',
        actionText: '去发布',
        onAction: () => appState.push('publish'),
        vertical: 40,
      ),
    ),
  );
}
