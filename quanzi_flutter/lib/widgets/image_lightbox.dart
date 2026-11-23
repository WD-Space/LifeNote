import 'package:flutter/material.dart';

/// 全屏看图：小红书式「查看大图」。
/// 图片按窗口自适应（contain 完整显示，不裁切），支持左右滑动切换、双指缩放。
Future<void> openImageLightbox(
  BuildContext context,
  List<String> urls, {
  int initialIndex = 0,
}) {
  if (urls.isEmpty) return Future.value();
  return showDialog(
    context: context,
    barrierColor: Colors.black,
    useSafeArea: false,
    builder: (_) => _ImageLightbox(urls: urls, initialIndex: initialIndex),
  );
}

class _ImageLightbox extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  const _ImageLightbox({required this.urls, this.initialIndex = 0});

  @override
  State<_ImageLightbox> createState() => _ImageLightboxState();
}

class _ImageLightboxState extends State<_ImageLightbox> {
  late final PageController _pageCtl;
  late int _page;

  @override
  void initState() {
    super.initState();
    _page = widget.initialIndex.clamp(0, widget.urls.length - 1);
    _pageCtl = PageController(initialPage: _page);
    WidgetsBinding.instance.addPostFrameCallback((_) => _precacheNeighbours());
  }

  /// 预加载当前图与相邻图，滑动时不再第一次转圈。
  void _precacheNeighbours() {
    if (!mounted) return;
    final indices = {_page - 1, _page, _page + 1};
    for (final i in indices) {
      if (i < 0 || i >= widget.urls.length) continue;
      precacheImage(NetworkImage(widget.urls[i]), context);
    }
  }

  @override
  void dispose() {
    _pageCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.urls.length;
    final cacheW = (MediaQuery.sizeOf(context).width *
            MediaQuery.devicePixelRatioOf(context))
        .clamp(320.0, 2160.0)
        .round();
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: EdgeInsets.zero,
      child: Container(
        constraints: const BoxConstraints.expand(),
        color: Colors.black,
        child: Stack(
          children: [
            PageView.builder(
              controller: _pageCtl,
              itemCount: total,
              onPageChanged: (i) {
                setState(() => _page = i);
                _precacheNeighbours();
              },
              itemBuilder: (ctx, i) => InteractiveViewer(
                minScale: 0.8,
                maxScale: 4,
                child: Center(
                  child:                   Image.network(
                    widget.urls[i],
                    fit: BoxFit.contain,
                    cacheWidth: cacheW,
                    gaplessPlayback: true,
                    loadingBuilder: (c, child, progress) {
                      if (progress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white70,
                        ),
                      );
                    },
                    errorBuilder: (c, e, s) => const Center(
                      child: Icon(Icons.broken_image_outlined,
                          color: Colors.white54, size: 40),
                    ),
                  ),
                ),
              ),
            ),
            // 关闭按钮
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon:
                      const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
            // 序号（多图时）
            if (total > 1)
              SafeArea(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${_page + 1} / $total',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
