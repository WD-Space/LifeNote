part of '../publish.dart';

/// 文字成图模板选择弹层：真实模板卡片等比缩放预览。
class _TemplatePickerSheet extends StatelessWidget {
  final String title;
  final String content;
  final String author;
  const _TemplatePickerSheet({
    required this.title,
    required this.content,
    required this.author,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSpace4, kSpace4, kSpace4, kSpace5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '选一个模板，把文字变成图片',
              style: TextStyle(
                fontSize: kFontLg,
                fontWeight: FontWeight.bold,
                color: kText,
              ),
            ),
            const SizedBox(height: kSpace4),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: kSpace3,
              crossAxisSpacing: kSpace3,
              childAspectRatio: 390 / 560,
              children: [
                for (final tpl in textCardTemplates)
                  QPressable(
                    onTap: () => Navigator.of(context).pop(tpl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(kRadiusMd),
                            child: Container(
                              decoration: BoxDecoration(
                                boxShadow: kCardShadow,
                                borderRadius: BorderRadius.circular(kRadiusMd),
                              ),
                              child: FittedBox(
                                fit: BoxFit.fill,
                                child: SizedBox(
                                  width: 390,
                                  height: 520,
                                  child: TextCardView(
                                    template: tpl,
                                    title: title,
                                    content: content,
                                    author: author,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: kSpace1),
                        Text(
                          tpl.name,
                          style: const TextStyle(
                            fontSize: kFontXs,
                            color: kSub,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 封面候选（视频抽帧 / 已选图片 / 当前封面），字节直接用于预览与提交。
class _CoverChoice {
  final String label;
  final List<int> bytes;
  const _CoverChoice(this.label, this.bytes);
}

/// 视频封面选择弹层：小红书「设置封面」式——抽帧横滑 + 已选图片备选。
class _CoverPickerSheet extends StatefulWidget {
  final List<_CoverChoice> frames;
  final List<_CoverChoice> images;
  final List<int>? initial;

  const _CoverPickerSheet({
    required this.frames,
    required this.images,
    this.initial,
  });

  @override
  State<_CoverPickerSheet> createState() => _CoverPickerSheetState();
}

class _CoverPickerSheetState extends State<_CoverPickerSheet> {
  _CoverChoice? _selected;

  bool _on(_CoverChoice c) =>
      _selected != null && identical(_selected!.bytes, c.bytes);

  @override
  Widget build(BuildContext context) {
    final frames = <_CoverChoice>[
      if (widget.initial != null) _CoverChoice('当前封面', widget.initial!),
      ...widget.frames,
    ];
    final hasAny = frames.isNotEmpty || widget.images.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(kSpace4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  '设置视频封面',
                  style: TextStyle(
                    fontSize: kFontLg,
                    fontWeight: FontWeight.bold,
                    color: kText,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 18, color: kSub),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: kSpace2),
            if (!hasAny)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: kSpace5),
                child: Center(
                  child: Text(
                    '当前环境无法抽帧，也还没有其他图片可选',
                    style: TextStyle(fontSize: kFontSm, color: kSub),
                  ),
                ),
              )
            else ...[
              if (frames.isNotEmpty) ...[
                const Text(
                  '视频帧（均匀取 6 帧）',
                  style: TextStyle(fontSize: kFontSm, color: kSub),
                ),
                const SizedBox(height: kSpace2),
                SizedBox(
                  height: 78,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: frames.length,
                    separatorBuilder: (_, _) => const SizedBox(width: kSpace2),
                    itemBuilder: (ctx, i) => _choiceTile(frames[i]),
                  ),
                ),
              ],
              if (widget.images.isNotEmpty) ...[
                const SizedBox(height: kSpace3),
                const Text(
                  '从已选图片中挑一张',
                  style: TextStyle(fontSize: kFontSm, color: kSub),
                ),
                const SizedBox(height: kSpace2),
                SizedBox(
                  height: 78,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.images.length,
                    separatorBuilder: (_, _) => const SizedBox(width: kSpace2),
                    itemBuilder: (ctx, i) => _choiceTile(widget.images[i]),
                  ),
                ),
              ],
            ],
            const SizedBox(height: kSpace4),
            Row(
              children: [
                Expanded(
                  child: QDialogSecondaryButton(
                    '恢复默认',
                    onTap: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: kSpace3),
                Expanded(
                  child: QDialogPrimaryButton(
                    _selected == null ? '先选一张' : '使用这张',
                    onTap: () {
                      final picked = _selected;
                      if (picked != null) Navigator.pop(context, picked.bytes);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _choiceTile(_CoverChoice c) {
    final on = _on(c);
    return QPressable(
      onTap: () => setState(() => _selected = c),
      child: Container(
        width: 104,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRadiusXs),
          border: Border.all(color: on ? kBrand : kLine, width: on ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(Uint8List.fromList(c.bytes), fit: BoxFit.cover),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: Colors.black54,
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  c.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: kFontBadge,
                  ),
                ),
              ),
            ),
            if (on)
              const Positioned(
                right: 2,
                top: 2,
                child: Icon(Icons.check_circle, color: kBrand, size: 16),
              ),
          ],
        ),
      ),
    );
  }
}
