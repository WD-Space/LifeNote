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
  const Waterfall(
      {super.key, required this.notes, required this.onOpen, this.onLike});

  @override
  Widget build(BuildContext context) {
    final cols = <List<Widget>>[[], []];
    final heights = <double>[0, 0];
    // 卡片实际可用宽度：屏宽 - 列表左右外边距 - 两列各占一半 - 卡片自身外边距。
    // 头图高度按图片比例算，估高必须用同一个宽度，否则两列分配会偏移。
    final cardW = (MediaQuery.sizeOf(context).width - kSpace2 * 2) / 2 -
        NoteCard.cardGap * 2;
    for (final n in notes) {
      final i = heights[0] <= heights[1] ? 0 : 1;
      cols[i].add(NoteCard(
        n,
        onOpen: () => onOpen(n),
        onLike: onLike == null ? null : () => onLike!(n),
      ));
      heights[i] += NoteCard.estimateHeight(n, cardW);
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
