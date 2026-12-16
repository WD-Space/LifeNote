import 'dart:convert';
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/waterfall.dart';

class TopicScreen extends StatefulWidget {
  final String topicId;
  const TopicScreen(this.topicId, {super.key});
  @override
  State<TopicScreen> createState() => _TopicScreenState();
}

class _TopicScreenState extends State<TopicScreen> {
  Topic? topic;
  List<Note> notes = [];

  @override
  void initState() {
    super.initState();
    try {
      final list = (jsonDecode(bridge.topics()) as List)
          .map((e) => Topic.fromJson(e))
          .toList();
      topic = list.firstWhere((t) => t.id == widget.topicId,
          orElse: () => list.first);
    } catch (_) {}
    try {
      notes = (jsonDecode(bridge.feed('discover')) as List)
          .map((e) => Note.fromJson(e))
          .toList();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, topic?.name ?? '话题', showBack: true),
      body: notes.isEmpty
          ? const QStateView(
              status: QViewStatus.empty,
              icon: Icons.topic_outlined,
              title: '这个话题还没有内容',
              desc: '来发布第一条相关笔记吧',
            )
          : ListView(
              children: [
                if (topic != null)
                  Container(
                    margin: const EdgeInsets.all(kSpace4),
                    padding: const EdgeInsets.all(kSpace5),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                        gradColor(topic!.grad),
                        gradColor(topic!.grad).withValues(alpha: 0.7)
                      ]),
                      borderRadius: BorderRadius.circular(kRadiusMd),
                      boxShadow: kCardShadow,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(kRadiusMd),
                          ),
                          alignment: Alignment.center,
                          child: Text(topic!.emoji,
                              style: const TextStyle(fontSize: 30)),
                        ),
                        const SizedBox(width: kSpace4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(topic!.name,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: kFontLg,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: kSpace1),
                              Text(
                                  '${topic!.participants} 人参与 · ${notes.length} 条笔记',
                                  style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: kFontXs)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: kSpace2),
                  child: Waterfall(
                    notes: notes,
                    onOpen: (n) => appState.push('noteDetail', n.id),
                    onLike: (_) {},
                  ),
                ),
              ],
            ),
    );
  }
}
