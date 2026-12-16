import 'package:flutter/material.dart';
import 'iframe_box_impl.dart'
    if (dart.library.js_interop) 'iframe_box_web.dart';

/// 应用内浏览器容器：Web 端用 iframe 内嵌第三方站点（类小程序/H5 壳），
/// 非 Web 端显示降级提示。
class IframeBox extends StatelessWidget {
  final String url;
  const IframeBox({super.key, required this.url});
  @override
  Widget build(BuildContext context) => buildIframe(context, url);
}
