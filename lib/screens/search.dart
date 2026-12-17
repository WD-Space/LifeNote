/// 搜索：只在本机空间内查找标题、正文与标签。
library;

import 'package:flutter/material.dart';
import '../app_state.dart';
import '../kv.dart';
import '../local/local_note_store.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/waterfall.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _historyKey = 'qz_search_history';
  final ctl = TextEditingController();
  List<String> history = [];
  List<Note> notes = [];
  bool searched = false;

  @override
  void initState() {
    super.initState();
    final raw = kvGet(_historyKey) ?? '';
    if (raw.isNotEmpty) history = raw.split('\n').where((e) => e.isNotEmpty).toList();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _doSearch(String q) {
    final query = q.trim().toLowerCase();
    if (query.isEmpty) return;
    final lower = query;
    notes = localNoteStore.notes
        .where((n) {
          final inTitle = n.title.toLowerCase().contains(lower);
          final inBody = n.content.toLowerCase().contains(lower);
          final inTags = n.tags.any((t) => t.toLowerCase().contains(lower));
          return inTitle || inBody || inTags;
        })
        .map((n) => LocalNoteStore.toNote(n, authorName: appState.displayName))
        .toList();
    history = [query, ...history.where((e) => e != query)].take(8).toList();
    kvSet(_historyKey, history.join('\n'));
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
                    hintText: '搜索本机内容、标签',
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
      body: searched ? _results() : _suggestions(),
    );
  }

  Widget _results() {
    if (notes.isEmpty) {
      return const QStateView(
        status: QViewStatus.empty,
        icon: Icons.search_off_rounded,
        title: '没有找到相关内容',
        desc: '换个关键词试试',
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: kSpace2, bottom: kSpace6),
      child: Waterfall(
        notes: notes,
        onOpen: (n) => appState.push('noteDetail', n.id),
      ),
    );
  }

  Widget _suggestions() {
    return ListView(
      padding: const EdgeInsets.all(kSpace4),
      children: [
        const Text(
          '搜索历史',
          style: TextStyle(fontSize: kFontBody, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: kSpace3),
        if (history.isEmpty)
          const Text(
            '还没有搜索记录',
            style: TextStyle(fontSize: kFontSm, color: kSub),
          )
        else
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            children: history.map((h) {
              return ActionChip(
                label: Text(h),
                onPressed: () {
                  ctl.text = h;
                  _doSearch(h);
                },
              );
            }).toList(),
          ),
        const SizedBox(height: kSpace5),
        const Text(
          '提示：可以按标题、正文或标签查找本机内容',
          style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.6),
        ),
      ],
    );
  }
}
