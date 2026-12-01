/// 视频抽帧（发布页封面候选）：壳内走原生桥（见 local_bridge.videoFrames），
/// 浏览器走 <video> + <canvas>；非 Web 测试环境返回空列表。
library;

import 'dart:typed_data';

import 'video_frame_stub.dart'
    if (dart.library.js_interop) 'video_frame_web.dart' as impl;

/// 从视频字节均匀抽 [count] 帧 JPEG（缩略边 360px）。失败返回空列表。
Future<List<Uint8List>> extractVideoFrames(Uint8List bytes, {int count = 6}) =>
    impl.extractVideoFrames(bytes, count: count);
