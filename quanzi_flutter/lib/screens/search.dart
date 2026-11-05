import 'dart:convert';
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/note_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final ctl = TextEditingController();
  List<String> history = [];
  List<String> hot = [];
  List<Note> notes = [];
  List<User> users = [];
  List<Topic> topics = [];
  bool searched = false;

  @override
  void initState() {
    super.initState();
    try {
      history = List<String>.from(jsonDecode(bridge.searchHistory()));
    } catch (_) {}
    try {
      hot = List<String>.from(jsonDecode(bridge.hotSearch()));
    } catch (_) {}
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _doSearch(String q) {
    if (q.trim().isEmpty) return;
    try {
      final r = jsonDecode(bridge.search(q));
      notes = (r['notes'] as List? ?? []).map((e) => Note.fromJson(e)).toList();
      users = (r['users'] as List? ?? []).map((e) => User.fromJson(e)).toList();
      topics = (r['topics'] as List? ?? [])
          .map((e) => Topic.fromJson(e))
          .toList();
    } catch (_) {
      notes = [];
      users = [];
      topics = [];
    }
    searched = true;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 56,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: kText),
          onPressed: () => appState.pop(),
        ),
        titleSpacing: 0,
        title: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: kSpace3),
          decoration: BoxDecoration(
            color: kField,
            borderRadius: BorderRadius.circular(kRadiusLg),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, size: 17, color: kSub),
              const SizedBox(width: kSpace2),
              Expanded(
                child: TextField(
                  controller: ctl,
                  autofocus: true,
                  onSubmitted: _doSearch,
                  style: const TextStyle(fontSize: kFontSm, color: kText),
                  decoration: const InputDecoration(
                    hintText: '搜索笔记 / 用户 / 话题',
                    hintStyle: TextStyle(fontSize: kFontSm, color: kSub),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _doSearch(ctl.text),
            child: const Text(
              '搜索',
              style: TextStyle(
                color: kBrand,
                fontSize: kFontBody,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: kSpace1),
        ],
      ),
      body: searched ? _result() : _suggest(),
    );
  }

  Widget _sectionTitle(String t, {String? count}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Text(
          t,
          style: const TextStyle(
            fontSize: kFontBody,
            fontWeight: FontWeight.bold,
            color: kText,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: kSpace2),
          Text(count, style: const TextStyle(fontSize: kFontXs, color: kSub)),
        ],
      ],
    ),
  );

  Widget _result() {
    final empty = notes.isEmpty && users.isEmpty && topics.isEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(kSpace4, kSpace4, kSpace4, kSpace6),
      children: [
        if (empty)
          const SizedBox(
            height: 320,
            child: QEmpty(
              icon: Icons.search_off_rounded,
              title: '没有找到相关内容',
              desc: '换个关键词试试，或去「推荐」逛逛',
              vertical: 80,
            ),
          ),
        if (users.isNotEmpty) ...[
          _sectionTitle('用户', count: '${users.length}'),
          QCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: users
                  .map(
                    (u) => QPressable(
                      onTap: () {
                        ctl.text = u.name;
                        _doSearch(u.name);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            Avatar(u.avatar, u.grad, size: 40),
                            const SizedBox(width: kSpace3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    u.name,
                                    style: const TextStyle(
                                      fontSize: kFontBody,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if ((u.desc ?? '').isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      u.desc!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: kFontXs,
                                        color: kSub,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: kSub,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: kSpace5),
        ],
        if (topics.isNotEmpty) ...[
          _sectionTitle('话题', count: '${topics.length}'),
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            children: topics
                .map(
                  (t) => QTag(
                    '${t.emoji} ${t.name}',
                    onTap: () => appState.push('topic', t.id),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: kSpace5),
        ],
        if (notes.isNotEmpty) ...[
          _sectionTitle('笔记', count: '${notes.length}'),
          ...notes.map(
            (n) => SizedBox(
              // 单列列表：卡片宽度= 屏宽 - 列表左右内边距
              height: NoteCard.estimateHeight(
                  n, MediaQuery.sizeOf(context).width - kSpace4 * 2),
              child: NoteCard(
                n,
                onOpen: () => appState.push('noteDetail', n.id),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _suggest() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(kSpace4, kSpace5, kSpace4, kSpace6),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '搜索历史',
              style: TextStyle(
                fontSize: kFontBody,
                fontWeight: FontWeight.bold,
                color: kText,
              ),
            ),
            if (history.isNotEmpty)
              QPressable(
                onTap: () => setState(() => history = []),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    size: 17,
                    color: kSub,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: kSpace3),
        if (history.isEmpty)
          const Text('还没有搜索记录', style: TextStyle(fontSize: kFontXs, color: kSub))
        else
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            children: history
                .map((h) => QTag(h, onTap: () => _doSearch(h)))
                .toList(),
          ),
        const SizedBox(height: kSpace6),
        const Row(
          children: [
            Icon(Icons.local_fire_department_rounded, size: 17, color: kBrand),
            SizedBox(width: 5),
            Text(
              '大家都在搜',
              style: TextStyle(
                fontSize: kFontBody,
                fontWeight: FontWeight.bold,
                color: kText,
              ),
            ),
          ],
        ),
        const SizedBox(height: kSpace3),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: hot
              .asMap()
              .entries
              .map(
                (e) => QTag(
                  '${e.key + 1} ${e.value}',
                  onTap: () {
                    ctl.text = e.value;
                    _doSearch(e.value);
                  },
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}
