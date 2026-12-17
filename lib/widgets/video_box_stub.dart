/// 非 Web 平台占位：原生端暂未接入播放器。
library;

import 'package:flutter/widgets.dart';

Widget buildVideoView(
  String url, {
  BoxFit fit = BoxFit.cover,
  bool muted = false,
}) {
  return Container(
    color: const Color(0xFF1A1A1A),
    alignment: Alignment.center,
    child: const Text(
      '视频暂不支持在当前设备播放',
      style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 12),
    ),
  );
}
