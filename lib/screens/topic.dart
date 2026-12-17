/// 标签页：查看本机空间中带有某个标签的内容。
library;

import 'package:flutter/material.dart';
import '../app_state.dart';
import '../local/local_note_store.dart';
import '../theme.dart';
import '../widgets/waterfall.dart';

class TopicScreen extends StatelessWidget {
  final String topicId;
  const TopicScreen(this.topicId, {super.key});

  @override
  Widget build(BuildContext context) {
    final notes = localNoteStore.notes
        .where((n) => n.tags.contains(topicId))
        .map((n) => LocalNoteStore.toNote(n, authorName: appState.displayName))
        .toList();
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '#$topicId', showBack: true),
      body: notes.isEmpty
          ? const QStateView(
              status: QViewStatus.empty,
              icon: Icons.topic_outlined,
              title: '这个标签还没有内容',
              desc: '发布时加上这个标签即可汇总到这里',
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.only(top: kSpace2, bottom: kSpace6),
              child: Waterfall(
                notes: notes,
                onOpen: (n) => appState.push('noteDetail', n.id),
              ),
            ),
    );
  }
}
