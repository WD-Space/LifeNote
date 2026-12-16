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
  /// 与发布页共用同一个令牌：面板内和标题行的「停止生成」都能中断请求。
  final AiCancelToken cancelToken;
  /// 选中候选后的回调：[use] 替换 or 追加由面板内按钮决定。
  const AiWritePanel({
    super.key,
    required this.title,
    required this.content,
    required this.cancelToken,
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

  @override
  void dispose() {
    // 面板关闭时不再等待模型：直接中断请求。
    widget.cancelToken.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    widget.cancelToken.reset(); // 停止后重试：复用同一令牌发起新请求
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final drafts = await AiWritingService.suggestDrafts(
        title: widget.title,
        content: widget.content,
        tags: widget.tags,
        cancelToken: widget.cancelToken,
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
    } on AiCancelledException {
      if (!mounted) return;
      setState(() => _loading = false); // 主动停止，不显示错误
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = AiWritingService.friendlyError(e);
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
                if (_loading)
                  QPressable(
                    onTap: () => widget.cancelToken.cancel(),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: kSpace2),
                      child: Text('停止生成',
                          style: TextStyle(fontSize: kFontXs, color: kBrand2)),
                    ),
                  ),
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
