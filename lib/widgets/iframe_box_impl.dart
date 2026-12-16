import 'package:flutter/material.dart';
import '../theme.dart';

/// 非 Web 平台的降级实现：无法内嵌浏览器，展示地址与提示。
Widget buildIframe(BuildContext context, String url) {
  return Container(
    color: kBg,
    alignment: Alignment.center,
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.public, size: 56, color: kSub),
        const SizedBox(height: 16),
        const Text('当前平台暂不支持内嵌打开',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(url,
            textAlign: TextAlign.center,
            style: const TextStyle(color: kSub, fontSize: 12)),
        const SizedBox(height: 8),
        const Text('将在 App 原生 WebView 中打开',
            style: TextStyle(color: kSub, fontSize: 13)),
      ],
    ),
  );
}
