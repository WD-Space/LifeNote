/// 浏览器抽帧：blob: URL → <video> seek → <canvas> drawImage → JPEG dataURL。
/// blob 与页面同源，canvas 不会被 taint。WKWebView 里对 lifenote:// 视频无效，
/// 那条路走原生桥（local_bridge.videoFrames）。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';

Future<List<Uint8List>> extractVideoFrames(Uint8List bytes, {int count = 6}) async {
  final url = html.Url.createObjectUrl(html.Blob([bytes]));
  final v = html.VideoElement()
    ..src = url
    ..muted = true
    ..preload = 'auto';
  try {
    await v.onLoadedMetadata.first.timeout(const Duration(seconds: 8));
    final duration = v.duration;
    if (!duration.isFinite || duration <= 0) return const <Uint8List>[];
    v.pause();
    final out = <Uint8List>[];
    for (var i = 0; i < count; i++) {
      final t = duration * (i + 0.5) / count;
      v.currentTime = t;
      await v.onSeeked.first.timeout(const Duration(seconds: 5));
      if (v.videoWidth <= 0 || v.videoHeight <= 0) continue;
      final c = html.CanvasElement(width: 360, height: 360);
      final sw = v.videoWidth;
      final sh = v.videoHeight;
      final side = sw < sh ? sw : sh;
      final ctx = c.getContext('2d') as html.CanvasRenderingContext2D;
      ctx.drawImageScaledFromSource(v, (sw - side) / 2, (sh - side) / 2,
          side, side, 0, 0, 360, 360);
      final dataUrl = c.toDataUrl('image/jpeg', 0.82);
      final b64 = dataUrl.substring(dataUrl.indexOf(',') + 1);
      out.add(Uint8List.fromList(base64Decode(b64)));
    }
    return out;
  } catch (_) {
    return const <Uint8List>[];
  } finally {
    v.src = '';
    html.Url.revokeObjectUrl(url);
  }
}
