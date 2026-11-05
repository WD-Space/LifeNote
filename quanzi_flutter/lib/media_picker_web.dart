/// Web 实现：dart:html 隐藏 file input，读取为字节。
library;

import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'media_picker.dart';

Future<MediaPick?> pickMedia({bool allowVideo = false}) async {
  final input = html.FileUploadInputElement()
    ..accept = allowVideo ? 'image/*,video/*' : 'image/*'
    ..multiple = false;
  input.style.display = 'none';
  html.document.body!.append(input);
  try {
    input.click();
    await input.onChange.first;
    final files = input.files;
    if (files == null || files.isEmpty) return null;
    final f = files.first;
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
    final bytes = result.asUint8List();
    var type = f.type;
    if (type.isEmpty) {
      type = allowVideo && _isVideoName(f.name) ? 'video/mp4' : 'image/jpeg';
    }
    return MediaPick(bytes, f.name, type);
  } finally {
    input.remove();
  }
}

bool _isVideoName(String name) {
  final n = name.toLowerCase();
  for (final ext in const ['mp4', 'webm', 'mov', 'm4v', 'ogv']) {
    if (n.endsWith('.$ext')) return true;
  }
  return false;
}
