/// 原生端视频播放：本机 `lifenote://media/<ref>` 与 HTTP(S) 视频走 video_player。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../local/local_bridge.dart' as lb;
import '../theme.dart';

const String _localPrefix = 'lifenote://media/';

Widget buildVideoView(
  String url, {
  BoxFit fit = BoxFit.cover,
  bool muted = false,
}) => _VideoBoxIo(url: url, fit: fit, muted: muted);

class _VideoBoxIo extends StatefulWidget {
  final String url;
  final BoxFit fit;
  final bool muted;

  const _VideoBoxIo({
    required this.url,
    required this.fit,
    required this.muted,
  });

  @override
  State<_VideoBoxIo> createState() => _VideoBoxIoState();
}

class _VideoBoxIoState extends State<_VideoBoxIo> {
  VideoPlayerController? _controller;
  Object? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _VideoBoxIo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _disposeController();
      _load();
    } else if (oldWidget.muted != widget.muted) {
      _controller?.setVolume(widget.muted ? 0 : 1);
    }
  }

  void _disposeController() {
    final old = _controller;
    _controller = null;
    old?.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    if (_error != null || _controller != null) {
      _error = null;
      _controller = null;
      if (mounted) setState(() {});
    }
    VideoPlayerController? controller;
    try {
      if (widget.url.startsWith(_localPrefix)) {
        final ref = widget.url.substring(_localPrefix.length);
        final path = await lb.localMediaPath(ref);
        if (path == null) throw StateError('本机视频不存在');
        controller = VideoPlayerController.file(File(path));
      } else {
        final uri = Uri.tryParse(widget.url);
        if (uri == null || !['http', 'https'].contains(uri.scheme)) {
          throw StateError('不支持的视频地址');
        }
        controller = VideoPlayerController.networkUrl(uri);
      }
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      await controller.initialize();
      await controller.setVolume(widget.muted ? 0 : 1);
      if (!mounted || generation != _generation) return;
      setState(() {});
    } catch (e) {
      await controller?.dispose();
      if (identical(_controller, controller)) _controller = null;
      if (mounted && generation == _generation) {
        setState(() => _error = e);
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_error != null || controller == null || !controller.value.isInitialized) {
      return Container(
        color: const Color(0xFF1A1A1A),
        alignment: Alignment.center,
        child: _error == null
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text(
                '视频暂不可播放',
                style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 12),
              ),
      );
    }

    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final playing = value.isPlaying;
        final video = SizedBox(
          width: value.size.width,
          height: value.size.height,
          child: VideoPlayer(controller),
        );
        return GestureDetector(
          onTap: () {
            if (playing) {
              controller.pause();
            } else {
              controller.play();
            }
          },
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (value.size.isEmpty)
                  const SizedBox.shrink()
                else if (widget.fit == BoxFit.cover)
                  FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: video,
                  )
                else
                  Center(
                    child: AspectRatio(
                      aspectRatio: value.aspectRatio,
                      child: VideoPlayer(controller),
                    ),
                  ),
                if (!playing)
                  Center(
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                if (widget.muted)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.music_off_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: VideoProgressIndicator(
                    controller,
                    allowScrubbing: true,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    colors: const VideoProgressColors(
                      playedColor: kBrand,
                      bufferedColor: Color(0x88FFFFFF),
                      backgroundColor: Color(0x55FFFFFF),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
