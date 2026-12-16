/// 文字成图：写文字 → 选模板 → 渲染成图片卡片（小红书式文字笔记）。
///
/// 实现要点：
/// - 卡片先以 Offstage/负偏移挂上 Overlay，等两帧（字体 ready）后用
///   RepaintBoundary.toImage 栅格化，避免豆腐块；
/// - 输出固定 1080 宽（pixelRatio = 1080/逻辑宽），尺寸稳定不随屏幕变化；
/// - 模板必须不透明底色（PNG 带 alpha 部分场景发黑）；
/// - 渲染失败（如不支持 toImage 的环境）返回 null，调用方给 toast 降级。
library;

import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 文字卡片模板。
class TextCardTemplate {
  final String id;
  final String name;
  final Color bg;
  final Color titleColor;
  final Color bodyColor;
  final Color authorColor;
  final Color lineColor;
  /// 内容板底色（null = 与背景同色直排）。
  final Color? panel;
  const TextCardTemplate({
    required this.id,
    required this.name,
    required this.bg,
    required this.titleColor,
    required this.bodyColor,
    required this.authorColor,
    required this.lineColor,
    this.panel,
  });
}

const List<TextCardTemplate> textCardTemplates = [
  TextCardTemplate(
    id: 'plain',
    name: '简约白',
    bg: Colors.white,
    titleColor: Color(0xFF1A1A1E),
    bodyColor: Color(0xFF3C3C43),
    authorColor: Color(0xFF9A9AA0),
    lineColor: Color(0xFFE8E8EC),
  ),
  TextCardTemplate(
    id: 'magazine',
    name: '杂志黑',
    bg: Color(0xFF17171C),
    titleColor: Colors.white,
    bodyColor: Color(0xFFD8D8DE),
    authorColor: Color(0xFF8A8A92),
    lineColor: Color(0xFF34343C),
  ),
  TextCardTemplate(
    id: 'journal',
    name: '暖色手账',
    bg: Color(0xFFFFF6EA),
    titleColor: Color(0xFF8C4A1F),
    bodyColor: Color(0xFF5C4634),
    authorColor: Color(0xFFB08A66),
    lineColor: Color(0xFFF0DEC8),
  ),
  TextCardTemplate(
    id: 'brand',
    name: '品牌橙',
    bg: Color(0xFFFF6B35),
    titleColor: Colors.white,
    bodyColor: Color(0xFFFFEDE2),
    authorColor: Color(0xFFFFD3BC),
    lineColor: Color(0x33FFFFFF),
    panel: Color(0x26FFFFFF),
  ),
];

/// 渲染文字卡片为 PNG（1080×1440）。失败返回 null。
Future<Uint8List?> renderTextCardPng(
  BuildContext context, {
  required TextCardTemplate template,
  required String title,
  required String content,
  required String author,
}) async {
  final key = GlobalKey();
  final overlay = Overlay.of(context);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -4000,
      top: 0,
      child: RepaintBoundary(
        key: key,
        child: TextCardView(
          template: template,
          title: title,
          content: content,
          author: author,
        ),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    // 等两帧：确保布局完成且字体子集已就绪（避免中文豆腐块）。
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || boundary.size.width == 0) return null;
    final ratio = 1080 / boundary.size.width;
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  } catch (_) {
    return null;
  } finally {
    entry.remove();
  }
}

/// 文字卡片视图：逻辑尺寸 390×520（输出 1080×1440，3:4 与封面习惯一致）。
class TextCardView extends StatelessWidget {
  final TextCardTemplate template;
  final String title;
  final String content;
  final String author;

  const TextCardView({
    super.key,
    required this.template,
    required this.title,
    required this.content,
    required this.author,
  });

  @override
  Widget build(BuildContext context) {
    final t = template;
    final body = content.trim().isEmpty ? title : content.trim();
    return ColoredBox(
      color: t.bg,
      child: SizedBox(
        width: 390,
        height: 520,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 30, 28, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 顶部装饰线
              Container(width: 34, height: 3, color: t.lineColor),
              const Spacer(flex: 2),
              if (title.isNotEmpty)
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1.35,
                    fontWeight: FontWeight.w800,
                    color: t.titleColor,
                    letterSpacing: -0.3,
                  ),
                ),
              const SizedBox(height: 16),
              Expanded(
                flex: 8,
                child: Container(
                  width: double.infinity,
                  padding: t.panel == null
                      ? EdgeInsets.zero
                      : const EdgeInsets.all(18),
                  decoration: t.panel == null
                      ? null
                      : BoxDecoration(
                          color: t.panel,
                          borderRadius: BorderRadius.circular(16),
                        ),
                  child: Text(
                    body,
                    maxLines: 13,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      height: 1.75,
                      color: t.bodyColor,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(top: 12),
                decoration: BoxDecoration(
                  border: Border(
                      top: BorderSide(color: t.lineColor, width: 1)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: t.authorColor.withValues(alpha: 0.25),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        author.isEmpty ? '圈' : author.substring(0, 1),
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: t.titleColor),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$author · 生活笔记',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: t.authorColor),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
