/// 频道式媒体拼贴网格：把一条笔记的多个媒体一次性铺开。
///
/// 借鉴 Telegram 频道的相册排版（一条消息打包一批素材，一眼看全）：
/// - 1 张：整张大图
/// - 2 张：左右等分
/// - 3 张：左 1 大 + 右 2 小（对齐 Telegram 相册的 1+2）
/// - 4 张：2x2 等分
/// - 5 张及以上：1 大 + N 小，最多平铺 9 张，多余显示「+N」
/// 视频格叠播放角标，有封面时显示封面；点击交给外部（全屏图 / 播放视频）。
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
    if (list.length == 1) return _tile(list.first, 0, height);

    final extra = medias.length - list.length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadiusMd),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: _layout(list, extra),
      ),
    );
  }

  Widget _layout(List<CollageMedia> list, int extra) {
    switch (list.length) {
      case 2:
        return Row(
          children: [
            Expanded(child: _tile(list[0], 0, height)),
            SizedBox(width: gap),
            Expanded(child: _tile(list[1], 1, height)),
          ],
        );
      case 3:
        // 左大右两小：Telegram 相册的经典 1+2。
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
        return _grid(list, 2, extra);
      default:
        // 5~9：左大 + 右 4~8 宫格（2 列），整体更接近截图里的资源帖。
        final rightCount = list.length - 1;
        final rows = (rightCount / 2).ceil();
        return Row(
          children: [
            Expanded(flex: 2, child: _tile(list[0], 0, height)),
            SizedBox(width: gap),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  for (var r = 0; r < rows; r++) ...[
                    Expanded(
                      child: Row(
                        children: [
                          for (var c = 0; c < 2; c++) ...[
                            if (r * 2 + c < rightCount)
                              Expanded(
                                child: _tile(
                                  list[1 + r * 2 + c],
                                  1 + r * 2 + c,
                                  (height - gap * (rows - 1)) / rows,
                                ),
                              )
                            else
                              const Expanded(child: SizedBox.expand()),
                            if (c == 0) SizedBox(width: gap),
                          ],
                        ],
                      ),
                    ),
                    if (r < rows - 1) SizedBox(height: gap),
                  ],
                ],
              ),
            ),
          ],
        );
    }
  }

  Widget _grid(List<CollageMedia> list, int cols, int extra) {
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
