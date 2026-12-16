/// 读取视频真实时长（秒）。仅用于角标展示：拿不到就返回 null，绝不编造。
/// Web 用 <video preload=metadata> 读真实时长并缓存；非 Web 测试环境返回 null。
library;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'video_duration_stub.dart'
    if (dart.library.js_interop) 'video_duration_web.dart' as impl;

/// 返回视频时长秒数；无法读取时返回 null。
Future<double?> videoDuration(String url) => impl.videoDuration(url);

/// 视频时长角标：异步读真实时长，读不到就不渲染（绝不编造 00:xx）。
/// [explicit] 若已有时长（如媒体库缓存）优先用它。
class VideoDurationBadge extends StatefulWidget {
  final String url;
  final String? explicit;
  const VideoDurationBadge({super.key, required this.url, this.explicit});

  @override
  State<VideoDurationBadge> createState() => _VideoDurationBadgeState();
}

class _VideoDurationBadgeState extends State<VideoDurationBadge> {
  String? _text;

  @override
  void initState() {
    super.initState();
    _text = widget.explicit;
    if (_text == null) {
      videoDuration(widget.url).then((sec) {
        if (!mounted || sec == null) return;
        setState(() => _text = _fmt(sec));
      });
    }
  }

  static String _fmt(double sec) {
    final s = sec.round();
    final m = s ~/ 60;
    final r = s % 60;
    return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    if (text == null || text.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(kRadiusXs),
      ),
      child: Text(text,
          style: const TextStyle(
              fontSize: kFontBadge, color: Colors.white, height: 1.2)),
    );
  }
}
