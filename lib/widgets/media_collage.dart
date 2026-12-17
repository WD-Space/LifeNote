/// 频道式媒体拼贴网格：把一条笔记的多个媒体一次性铺开。
///
/// 借鉴频道相册排版（一条消息打包一批素材，一眼看全）：
/// - 1 张：整张大图
/// - 2 张：左右等分
/// - 3 张：左 1 大 + 右 2 小
/// - 4 张：左 1 大 + 右 3 小
/// - 5 张：上 2 下 3
/// - 6/9 张：3 列 N 宫格；7/8 张按行补齐，多余位置留空
/// - 超过 9 张：只显示 9 格，第 9 格叠「+N」
/// 图片与视频按传入顺序混排（发布时已保证图片在前、视频在后）。
library;

import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'video_box.dart';
import 'video_duration.dart';

/// 一个媒体格子的展示信息。
class CollageMedia {
  final String url;
  final bool isVideo;
  /// 可选时长文本（如 00:49），为空则不显示角标。
  final String? duration;

  const CollageMedia({
    required this.url,
    this.isVideo = false,
    this.duration,
  });

  factory CollageMedia.fromUrl(String url) => CollageMedia(
        url: url,
        isVideo: Note.pathIsVideo(url),
      );
}

/// 频道式拼贴网格。
/// [medias] 为已排序的媒体；[onTap] 收到被点中的索引。
/// [gap] 格间距，[height] 整块网格高度。
class MediaCollage extends StatelessWidget {
  final List<CollageMedia> medias;
  final ValueChanged<int>? onTap;
  final double gap;
  final double height;

  const MediaCollage({
    super.key,
    required this.medias,
    this.onTap,
    this.gap = 2,
    this.height = 260,
  });

  @override
  Widget build(BuildContext context) {
    final list = medias.take(9).toList(growable: false);
    if (list.isEmpty) return const SizedBox.shrink();

    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadiusMd),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: list.length == 1 ? _tile(list.first, 0, height) : _layout(list),
      ),
    );
  }

  Widget _layout(List<CollageMedia> list) {
    switch (list.length) {
      case 2:
        return _row(list, 0, 2, height);
      case 3:
        // 左大右两小。
        return Row(
          children: [
            Expanded(flex: 2, child: _tile(list[0], 0, height)),
            SizedBox(width: gap),
            Expanded(
              flex: 1,
              child: Column(
                children: [
                  Expanded(child: _tile(list[1], 1, (height - gap) / 2)),
                  SizedBox(height: gap),
                  Expanded(child: _tile(list[2], 2, (height - gap) / 2)),
                ],
              ),
            ),
          ],
        );
      case 4:
        // 左大右三小：对齐「1 图 + 3 图/视频」的频道帖样式。
        final rightH = (height - gap * 2) / 3;
        return Row(
          children: [
            Expanded(flex: 3, child: _tile(list[0], 0, height)),
            SizedBox(width: gap),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  _tile(list[1], 1, rightH),
                  SizedBox(height: gap),
                  _tile(list[2], 2, rightH),
                  SizedBox(height: gap),
                  _tile(list[3], 3, rightH),
                ],
              ),
            ),
          ],
        );
      case 5:
        // 上 2 下 3：视频多在上面的频道帖常见排版。
        final usable = height - gap;
        final topH = usable * 3 / 5;
        final bottomH = usable - topH;
        return Column(
          children: [
            SizedBox(height: topH, child: _row(list, 0, 2, topH)),
            SizedBox(height: gap),
            SizedBox(height: bottomH, child: _row(list, 2, 3, bottomH)),
          ],
        );
      default:
        // 6/9 张为均匀 3 列；7/8 张按行补齐，尾行留空。
        return _grid(list, 3);
    }
  }

  Widget _row(List<CollageMedia> list, int start, int count, double rowH) {
    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: _tile(list[start + i], start + i, rowH)),
        ],
      ],
    );
  }

  Widget _grid(List<CollageMedia> list, int cols) {
    final rows = (list.length / cols).ceil();
    return Column(
      children: [
        for (var r = 0; r < rows; r++) ...[
          Expanded(
            child: Row(
              children: [
                for (var c = 0; c < cols; c++) ...[
                  if (r * cols + c < list.length)
                    Expanded(
                      child: _tile(
                        list[r * cols + c],
                        r * cols + c,
                        (height - gap * (rows - 1)) / rows,
                      ),
                    )
                  else
                    const Expanded(child: SizedBox.expand()),
                  if (c < cols - 1) SizedBox(width: gap),
                ],
              ],
            ),
          ),
          if (r < rows - 1) SizedBox(height: gap),
        ],
      ],
    );
  }

  Widget _tile(CollageMedia m, int index, double tileH) {
    final showExtra = index == 8 && medias.length > 9;
    return GestureDetector(
      onTap: () => onTap?.call(index),
      child: SizedBox(
        width: double.infinity,
        height: tileH,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 视频：用原生播放视图当封面（静态首帧）；图片：异步加载。
            if (m.isVideo)
              buildVideoView(m.url, fit: BoxFit.cover)
            else
              QAsyncImage(
                m.url,
                width: double.infinity,
                height: tileH,
                fit: BoxFit.cover,
                fallback: Container(color: kField),
              ),
            // 视频中央播放图标
            if (m.isVideo)
              Center(
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 20),
                ),
              ),
            // 左上角时长角标（Telegram 视频消息样式）：显式时长优先，
            // 否则异步读真实时长（读不到不显示，绝不编造）。
            if (m.isVideo)
              Positioned(
                left: 6,
                top: 6,
                child: (m.duration != null && m.duration!.isNotEmpty)
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(kRadiusXs),
                        ),
                        child: Text(m.duration!,
                            style: const TextStyle(
                                color: Colors.white, fontSize: kFontBadge)),
                      )
                    : VideoDurationBadge(url: m.url),
              ),
            // 超出 9 张的「+N」
            if (showExtra)
              Container(
                color: Colors.black.withValues(alpha: 0.5),
                alignment: Alignment.center,
                child: Text(
                  '+${medias.length - 9}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 秒 → mm:ss 文本。
String formatDuration(num? seconds) {
  if (seconds == null || !seconds.isFinite || seconds <= 0) return '';
  final s = seconds.round();
  final m = s ~/ 60;
  final r = s % 60;
  return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
}
