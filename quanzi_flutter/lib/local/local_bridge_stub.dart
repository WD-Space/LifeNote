/// 非 Web 平台 stub：无本地桥（VM 单测跑这里，避免触碰 JS）。
library;

import 'local_bridge.dart';

bool get available => false;

Future<List<LocalMediaRef>> pickMediaLocal(
        {bool allowVideo = true, bool videoOnly = false, int maxCount = 9}) async =>
    const [];

Future<List<int>?> readLocalMedia(String ref) async => null;

Future<List<List<int>>> videoFrames(String ref, {int count = 6}) async =>
    const [];

Future<bool> saveNotesJson(String json) async => false;

Future<String> readNotesJson() async => '';

Future<bool> saveOutboxJson(String json) async => false;

Future<String> readOutboxJson() async => '';

Future<void> deleteLocalMedia(String ref) async {}

Future<LocalMediaRef?> importMediaBytes(List<int> bytes, String name) async =>
    null;

Future<Map<String, dynamic>> httpRequest({
  required String method,
  required String url,
  required Map<String, String> headers,
  required String body,
  int timeoutMs = 60000,
}) async =>
    {'error': '当前平台不支持原生 HTTP 桥'};

Future<bool> netOnline() async => true;

Stream<bool> netChangeStream() => const Stream.empty();
