/// 频道资料页「媒体」Tab 的密集网格：把频道历史全部图片/视频铺成 3 列小方格。
/// 借鉴 Telegram 频道资料页的媒体库排版（这是信息设计，不是内容）：
/// - 3 列等分、2px 间距、正方形格子
/// - 视频格叠播放角标 + 左上角真实时长角标（读不到则不显示，不编造）
/// - 点击交给外部（看图册 / 进笔记详情播放）
library;

import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'video_box.dart';
import 'video_duration.dart';

class GridMedia {
  final String url;
  final bool isVideo;
  const GridMedia(this.url, {this.isVideo = false});

  factory GridMedia.fromUrl(String url) =>
      GridMedia(url, isVideo: Note.pathIsVideo(url));
}

/// 频道媒体库密集网格。
class MediaLibraryGrid extends StatelessWidget {
  final List<GridMedia> medias;
  final ValueChanged<int>? onTap;
  final int crossAxisCount;

  const MediaLibraryGrid({
    super.key,
    required this.medias,
    this.onTap,
    this.crossAxisCount = 3,
  });

  @override
  Widget build(BuildContext context) {
    if (medias.isEmpty) {
      return const QStateView(
        status: QViewStatus.empty,
        icon: Icons.photo_library_outlined,
        title: '还没有媒体',
        desc: '频道发布图片或视频后，会汇总在这里',
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(2),
      itemCount: medias.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemBuilder: (_, i) => _Tile(m: medias[i], onTap: () => onTap?.call(i)),
    );
  }
}

class _Tile extends StatelessWidget {
  final GridMedia m;
  final VoidCallback onTap;
  const _Tile({required this.m, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (m.isVideo)
              buildVideoView(m.url, fit: BoxFit.cover)
            else
              QAsyncImage(
                m.url,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                fallback: Container(color: kField),
              ),
            if (m.isVideo) ...[
              Center(
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.42),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 18),
                ),
              ),
              Positioned(
                left: 5,
                top: 5,
                child: VideoDurationBadge(url: m.url),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
