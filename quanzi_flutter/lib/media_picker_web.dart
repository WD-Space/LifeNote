/// Web 实现：dart:html 隐藏 file input，读取为字节。
library;

import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'media_picker.dart';

Future<MediaPick?> pickMedia({bool allowVideo = false}) async {
  final list = await pickMediaList(allowVideo: allowVideo, max: 1);
  return list.isEmpty ? null : list.first;
}

/// 多选：一次可选多张图片/视频（上限由调用方控制）。
/// 用户取消或环境不支持（如未实现 runOpenPanel 的壳）返回空列表。
Future<List<MediaPick>> pickMediaList(
    {bool allowVideo = false, int max = 9}) async {
  final input = html.FileUploadInputElement()
    ..accept = allowVideo ? 'image/*,video/*' : 'image/*'
    ..multiple = max > 1;
  input.style.display = 'none';
  html.document.body!.append(input);
  try {
    input.click();
    await input.onChange.first;
    final files = input.files;
    if (files == null || files.isEmpty) return const [];
    final out = <MediaPick>[];
    for (final f in files) {
      if (out.length >= max) break;
      final bytes = await _readBytes(f);
      if (bytes == null) continue;
      var type = f.type;
      if (type.isEmpty) {
        type = allowVideo && _isVideoName(f.name) ? 'video/mp4' : 'image/jpeg';
      }
      out.add(MediaPick(bytes, f.name, type));
    }
    return out;
  } finally {
    input.remove();
  }
}

Future<Uint8List?> _readBytes(html.File f) async {
  final reader = html.FileReader();
  final done = Completer<void>();
  final failed = Completer<void>();
  reader.onLoadEnd.first.then((_) {
    if (!done.isCompleted) done.complete();
  });
  reader.onError.first.then((_) {
    if (!failed.isCompleted) failed.complete();
  });
  reader.readAsArrayBuffer(f);
  await Future.any([done.future, failed.future]);
  final result = reader.result;
  if (result is! ByteBuffer) return null;
  return result.asUint8List();
}

bool _isVideoName(String name) {
  final n = name.toLowerCase();
  for (final ext in const ['mp4', 'webm', 'mov', 'm4v', 'ogv']) {
    if (n.endsWith('.$ext')) return true;
  }
  return false;
}
