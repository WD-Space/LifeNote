/// 非 Web 平台 stub：无 DOM，无法抽帧（VM 单测走这里）。
library;

import 'dart:typed_data';

Future<List<Uint8List>> extractVideoFrames(Uint8List bytes, {int count = 6}) async =>
    const <Uint8List>[];
