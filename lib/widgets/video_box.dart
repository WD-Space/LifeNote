/// 视频播放视图：Web 用原生 <video> 平台视图，其它平台给出占位提示。
library;

import 'package:flutter/widgets.dart';

import 'video_box_stub.dart'
    if (dart.library.io) 'video_box_io.dart'
    if (dart.library.js_interop) 'video_box_web.dart' as impl;

/// 构建一个可直接播放的视频视图（带原生控件）。
/// [muted] 为 true 时静音视频原声，避免和笔记背景音乐叠音。
Widget buildVideoView(
  String url, {
  BoxFit fit = BoxFit.cover,
  bool muted = false,
}) => impl.buildVideoView(url, fit: fit, muted: muted);
