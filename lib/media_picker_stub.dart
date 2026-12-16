/// 非 Web 平台：暂不支持本地文件选择。
library;

import 'media_picker.dart';

Future<MediaPick?> pickMedia({bool allowVideo = false}) async => null;

Future<List<MediaPick>> pickMediaList(
        {bool allowVideo = true, int max = 9}) async =>
    const [];
