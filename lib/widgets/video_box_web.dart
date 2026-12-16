/// Web 实现：把原生 <video controls> 作为平台视图嵌入 Flutter 画布。
library;

import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

int _seq = 0;
final Set<String> _registered = <String>{};

Widget buildVideoView(String url, {BoxFit fit = BoxFit.cover}) {
  // 每个 URL 只注册一次 view factory，避免反复 build 造成注册表膨胀。
  final key = 'qz-video-${url.hashCode}';
  if (!_registered.contains(key)) {
    _registered.add(key);
    ui_web.platformViewRegistry.registerViewFactory(key, (int viewId) {
      final v = html.VideoElement()
        ..src = url
        ..controls = true
        ..autoplay = false
        ..setAttribute('playsinline', '')
        ..setAttribute('preload', 'metadata');
      v.style
        ..width = '100%'
        ..height = '100%'
        ..objectFit = fit == BoxFit.cover ? 'cover' : 'contain'
        ..backgroundColor = '#000'
        ..borderRadius = '0';
      return v;
    });
  }
  // HtmlElementView 的 key 用自增值，保证多个视频各自独立挂载。
  return HtmlElementView(key: ValueKey('${key}_${_seq++}'), viewType: key);
}
