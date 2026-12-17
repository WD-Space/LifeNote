import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../lan/lan_video_controller.dart';
import '../theme.dart';

/// 家庭空间视频预览：通过主机的 Bearer 令牌读取，不把视频上传云端。
class LanVideoPreview extends StatefulWidget {
  final String url;
  final String token;
  final String? cachedPath;
  final double width;
  final double height;
  final bool muted;

  const LanVideoPreview({
    super.key,
    required this.url,
    required this.token,
    this.cachedPath,
    this.width = double.infinity,
    this.height = 180,
    this.muted = false,
  });

  @override
  State<LanVideoPreview> createState() => _LanVideoPreviewState();
}

class _LanVideoPreviewState extends State<LanVideoPreview> {
  VideoPlayerController? _controller;
  Object? _error;

  void _onPlayerChanged() {
    if (mounted) setState(() {});
  }

  void _createController() {
    _error = null;
    final controller = widget.cachedPath == null
        ? VideoPlayerController.networkUrl(
            Uri.parse(widget.url),
            httpHeaders: {'Authorization': 'Bearer ${widget.token}'},
          )
        : cachedVideoController(widget.cachedPath!);
    _controller = controller;
    if (controller == null) {
      _error = StateError('缓存视频不可用');
      return;
    }
    controller.addListener(_onPlayerChanged);
    controller
        .initialize()
        .then((_) async {
          await controller.setVolume(widget.muted ? 0 : 1);
          if (mounted) setState(() {});
        })
        .catchError((error) {
          if (mounted) setState(() => _error = error);
        });
  }

  @override
  void initState() {
    super.initState();
    _createController();
  }

  @override
  void didUpdateWidget(covariant LanVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cachedPath != widget.cachedPath ||
        oldWidget.url != widget.url ||
        oldWidget.token != widget.token) {
      final old = _controller;
      old?.removeListener(_onPlayerChanged);
      old?.dispose();
      _createController();
    } else if (oldWidget.muted != widget.muted) {
      _controller?.setVolume(widget.muted ? 0 : 1);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onPlayerChanged);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return _fallback(Icons.video_file_outlined);
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        width: widget.width,
        height: widget.height,
        color: kField,
        alignment: Alignment.center,
        child: const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return GestureDetector(
      onTap: () {
        setState(() {
          controller.value.isPlaying ? controller.pause() : controller.play();
        });
      },
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black,
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),
            ),
            if (!controller.value.isPlaying)
              const Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xAA000000),
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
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
  }

  Widget _fallback(IconData icon) => Container(
    width: widget.width,
    height: widget.height,
    color: kField,
    alignment: Alignment.center,
    child: Icon(icon, color: kSub, size: 34),
  );
}
