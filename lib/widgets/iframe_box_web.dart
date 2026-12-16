import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

final Set<String> _registered = <String>{};

/// Web 平台实现：iframe 内嵌第三方站点。
Widget buildIframe(BuildContext context, String url) {
  final key = 'appview-${url.hashCode}';
  if (!_registered.contains(key)) {
    ui_web.platformViewRegistry.registerViewFactory(key, (int viewId) {
      return html.IFrameElement()
        ..src = url
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.border = 'none';
    });
    _registered.add(key);
  }
  return HtmlElementView(viewType: key);
}
