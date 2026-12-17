/// Web 实现：把原生 <video controls> 作为平台视图嵌入 Flutter 画布。
library;

import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

final Set<String> _registered = <String>{};

Widget buildVideoView(
  String url, {
  BoxFit fit = BoxFit.cover,
  bool muted = false,
}) {
  // URL + fit + muted 共同决定 viewType，避免配置被固化或 hashCode 碰撞。
  final key =
      'qz-video-${Uri.encodeComponent(url)}-${fit == BoxFit.cover ? 'cover' : 'contain'}-${muted ? 'muted' : 'sound'}';
  if (!_registered.contains(key)) {
    _registered.add(key);
    ui_web.platformViewRegistry.registerViewFactory(key, (int viewId) {
      final v = html.VideoElement()
        ..src = url
        ..controls = true
        ..autoplay = false
        ..muted = muted;
      if (muted) v.volume = 0;
      v.setAttribute('playsinline', '');
      v.setAttribute('preload', 'metadata');
      v.style
        ..width = '100%'
        ..height = '100%'
        ..objectFit = fit == BoxFit.cover ? 'cover' : 'contain'
        ..backgroundColor = '#000'
        ..borderRadius = '0';
      return v;
    });
  }
  return HtmlElementView(key: ValueKey(key), viewType: key);
}
