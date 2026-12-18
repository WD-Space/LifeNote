/// 非 Web 平台 stub：无本地桥（VM 单测跑这里，避免触碰 JS）。
library;

import 'local_bridge.dart';

bool get available => false;
bool get lanHostAvailable => false;

Future<void> initializeLocalBridge() async {}

Future<List<LocalMediaRef>> pickMediaLocal(
        {bool allowVideo = true, bool videoOnly = false, int maxCount = 9}) async =>
    const [];

Future<List<int>?> readLocalMedia(String ref) async => null;
Future<String?> localMediaPath(String ref) async => null;
Future<List<LocalMediaRef>> pickAudioLocal() async => const [];

Future<List<List<int>>> videoFrames(String ref, {int count = 6}) async =>
    const [];

Future<bool> saveNotesJson(String json) async => false;

Future<String> readNotesJson() async => '';

Future<bool> saveDraftJson(String json) async => false;
Future<String> readDraftJson() async => '';
Future<void> deleteDraftJson() async {}

Future<void> deleteLocalMedia(String ref) async {}

Future<List<Map<String, dynamic>>> listLocalMediaFiles() async => const [];

Future<Map<String, dynamic>> startLanHost() async =>
    {'running': false, 'error': '当前平台不支持局域网主机'};

Future<Map<String, dynamic>> stopLanHost() async => {'running': false};

Future<Map<String, dynamic>> lanHostStatus() async => {'running': false};

Future<Map<String, dynamic>> rotateLanHostToken() async =>
    {'running': false, 'error': '当前平台不支持局域网主机'};

Future<Map<String, dynamic>> setLanShareScope({
  required String mode,
  required List<String> channels,
}) async => {'running': false, 'error': '当前平台不支持局域网主机'};

Future<List<Map<String, dynamic>>> discoverLanHosts() async => const [];

Stream<void> libraryChangedStream() => const Stream.empty();

Future<LocalMediaRef?> importMediaBytes(List<int> bytes, String name) async =>
    null;

Future<Map<String, dynamic>> httpRequest({
  required String method,
  required String url,
  required Map<String, String> headers,
  required String body,
  int timeoutMs = 60000,
  String? requestId,
}) async =>
    {'error': '当前平台不支持原生 HTTP 桥'};

Future<void> cancelHttpRequest(String requestId) async {}

Future<bool> netOnline() async => true;

Stream<bool> netChangeStream() => const Stream.empty();
