import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';
import 'note_card.dart';

/// 两列真瀑布流：按最短列堆叠，卡片高度随内容类型错落。
/// 相比 GridView 固定 childAspectRatio，能还原小红书式参差布局。
class Waterfall extends StatelessWidget {
  final List<Note> notes;
  final void Function(Note) onOpen;
  final void Function(Note)? onLike;
  final void Function(Note)? onLongPress;
  /// 每条笔记的自定义角标文案（如本机笔记的「仅本机/待发布」）。
  final String? Function(Note)? badgeFor;
  /// 当前列表滚动偏移；为 null 时不做离屏裁剪（适配短列表/无权监听滚动的页面）。
  final double? scrollOffset;
  const Waterfall({
    super.key,
    required this.notes,
    required this.onOpen,
    this.onLike,
    this.onLongPress,
    this.badgeFor,
    this.scrollOffset,
  });

  /// 每列目标宽度：手机约 2 列，桌面按可用宽度铺到最多 5 列。
  static const double _targetColWidth = 216;
  static const int _minCols = 2;
  static const int _maxCols = 5;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    // 可用宽度扣掉列表左右外边距，再按目标列宽算列数。
    final available = media.width - kSpace2 * 2;
    final count = (available / _targetColWidth).floor().clamp(_minCols, _maxCols);
    final cols = List<List<Widget>>.generate(count, (_) => <Widget>[]);
    final heights = List<double>.filled(count, 0);
    // 卡片实际可用宽度：均分一列后再扣卡片自身外边距。
    // 头图高度按图片比例算，估高必须用同一个宽度，否则分列会偏移。
    final cardW = available / count - NoteCard.cardGap * 2;
    final viewportH = media.height;
    final offset = scrollOffset;
    final visibleFrom = (offset ?? 0) - 600;
    final visibleTo = offset == null ? double.infinity : offset + viewportH + 900;
    for (final n in notes) {
      // 按最短列堆叠，还原小红书式参差瀑布流。
      var i = 0;
      for (var c = 1; c < count; c++) {
        if (heights[c] < heights[i]) i = c;
      }
      final h = NoteCard.estimateHeight(n, cardW);
      final top = heights[i];
      final bottom = top + h;
      if (bottom < visibleFrom || top > visibleTo) {
        // 离屏卡片只占位，保留布局与滚动高度，不构建图片/动画。
        cols[i].add(SizedBox(height: h));
      } else {
        cols[i].add(NoteCard(
          n,
          onOpen: () => onOpen(n),
          onLike: onLike == null ? null : () => onLike!(n),
          onLongPress:
              onLongPress == null ? null : () => onLongPress!(n),
          badgeText: badgeFor?.call(n),
        ));
      }
      heights[i] = bottom;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kSpace2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final col in cols)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: col,
              ),
            ),
        ],
      ),
    );
  }
}
