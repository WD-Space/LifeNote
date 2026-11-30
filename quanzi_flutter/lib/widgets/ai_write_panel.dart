/// AI 帮写面板：仿微信「小微」——点开后给出 3 条候选文案，
/// 每条可「替换」或「追加」到正文；失败可重试。
library;

import 'package:flutter/material.dart';
import '../services/ai_writing_service.dart';
import '../theme.dart';

class AiWritePanel extends StatefulWidget {
  final String title;
  final String content;
  final List<String> tags;
  /// 选中候选后的回调：[use] 替换 or 追加由面板内按钮决定。
  const AiWritePanel({
    super.key,
    required this.title,
    required this.content,
    this.tags = const [],
  });

  @override
  State<AiWritePanel> createState() => _AiWritePanelState();
}

class _AiWritePanelState extends State<AiWritePanel> {
  bool _loading = true;
  String? _error;
  List<String> _drafts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final drafts = await AiWritingService.suggestDrafts(
        title: widget.title,
        content: widget.content,
        tags: widget.tags,
      );
      if (!mounted) return;
      if (drafts.isEmpty) {
        setState(() {
          _loading = false;
          _error = '没有生成候选，再试一次吧';
        });
        return;
      }
      setState(() {
        _loading = false;
        _drafts = drafts;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst(RegExp(r'^\w+(?:Error|Exception):\s*'), '');
      });
    }
  }

  void _use(String text, {bool append = false}) {
    Navigator.of(context).pop(text == '' ? null : (text, append));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSpace4, kSpace4, kSpace4, kSpace5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, size: 18, color: kBrand),
                const SizedBox(width: kSpace2),
                const Text('AI 帮写',
                    style: TextStyle(
                        fontSize: kFontLg,
                        fontWeight: FontWeight.bold,
                        color: kText)),
                const Spacer(),
                QPressable(
                  onTap: _loading ? null : _load,
                  child: const Padding(
                    padding: EdgeInsets.all(kSpace1),
                    child: Icon(Icons.refresh_rounded, size: 18, color: kSub),
                  ),
                ),
              ],
            ),
            const SizedBox(height: kSpace3),
            if (_loading) ...[
              for (var i = 0; i < 3; i++) ...[
                Container(
                  height: 64,
                  decoration: BoxDecoration(
                    color: kField,
                    borderRadius: BorderRadius.circular(kRadiusMd),
                  ),
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: kSpace3),
                  child: const Text('正在构思…',
                      style: TextStyle(fontSize: kFontSm, color: kSub)),
                ),
                const SizedBox(height: kSpace2),
              ],
            ] else if (_error != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(kSpace3),
                decoration: BoxDecoration(
                  color: kField,
                  borderRadius: BorderRadius.circular(kRadiusMd),
                ),
                child: Text(_error!,
                    style: const TextStyle(fontSize: kFontSm, color: kSub)),
              ),
              const SizedBox(height: kSpace3),
              Center(
                child: QGhostButton('重试', icon: Icons.refresh_rounded, onTap: _load),
              ),
            ] else
              ..._drafts.map((d) => Padding(
                    padding: const EdgeInsets.only(bottom: kSpace2),
                    child: Container(
                      padding: const EdgeInsets.all(kSpace3),
                      decoration: BoxDecoration(
                        color: kField,
                        borderRadius: BorderRadius.circular(kRadiusMd),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d,
                              style: const TextStyle(
                                  fontSize: kFontSm,
                                  height: 1.6,
                                  color: kText)),
                          const SizedBox(height: kSpace2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              QGhostButton('追加',
                                  icon: Icons.playlist_add_rounded,
                                  onTap: () => _use(d, append: true)),
                              const SizedBox(width: kSpace2),
                              QGhostButton('使用',
                                  icon: Icons.check_rounded,
                                  onTap: () => _use(d)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}
