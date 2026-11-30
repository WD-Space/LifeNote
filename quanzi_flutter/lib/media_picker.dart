/// 图片 / 视频选择器：Web 用隐藏的 <input type=file>，非 Web 平台暂不支持。
library;

import 'media_picker_stub.dart'
    if (dart.library.js_interop) 'media_picker_web.dart' as impl;

/// 一次选中的媒体（图片或视频）。bytes 为原始文件字节，交给云存储上传。
class MediaPick {
  final List<int> bytes;
  final String name;
  final String contentType;

  const MediaPick(this.bytes, this.name, this.contentType);

  /// 是否视频（按 MIME 或扩展名判断，双保险）。
  bool get isVideo {
    if (contentType.startsWith('video')) return true;
    final n = name.toLowerCase();
    for (final ext in const ['mp4', 'webm', 'mov', 'm4v', 'ogv']) {
      if (n.endsWith('.$ext')) return true;
    }
    return false;
  }

  int get sizeBytes => bytes.length;

  /// 友好体积文案（上传提示与超限提示用）。
  String get sizeText {
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)}MB';
    return '${(sizeBytes / 1024).round()}KB';
  }
}

/// 弹出系统选图框（仅图片），用户取消返回 null。
Future<MediaPick?> pickImage() => impl.pickMedia(allowVideo: false);

/// 弹出系统选择框（图片 + 视频），用户取消返回 null。
Future<MediaPick?> pickMediaWithVideo() => impl.pickMedia(allowVideo: true);

/// 多选（图片 + 视频），返回列表（可能为空：用户取消或环境不支持）。
Future<List<MediaPick>> pickMediaList({bool allowVideo = true, int max = 9}) =>
    impl.pickMediaList(allowVideo: allowVideo, max: max);
