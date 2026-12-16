/// 浏览器读视频真实时长：临时 <video preload=metadata>，loadedmetadata 拿 duration。
/// 结果按 URL 缓存，避免密集网格里重复探测。读不到返回 null（不编造）。
library;

import 'dart:async';
import 'dart:html' as html;

final Map<String, double?> _cache = {};

Future<double?> videoDuration(String url) async {
  if (url.isEmpty) return null;
  if (_cache.containsKey(url)) return _cache[url];
  final v = html.VideoElement()
    ..src = url
    ..muted = true
    ..preload = 'metadata';
  try {
    await v.onLoadedMetadata.first.timeout(const Duration(seconds: 6));
    final d = v.duration;
    final ok = d.isFinite && d > 0;
    final result = ok ? d.toDouble() : null;
    _cache[url] = result;
    return result;
  } catch (_) {
    // 探测失败的不缓存为 null 之外的状态；下次仍可重试，但高频网格里可接受。
    _cache[url] = null;
    return null;
  }
}
