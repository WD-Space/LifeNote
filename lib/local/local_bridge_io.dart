/// 原生端本地桥：手机（iOS / Android）上真正落盘的本机空间。
///
/// 与 macOS 壳的 Web 桥保持同一契约：笔记 JSON + 媒体目录都在应用私有目录，
/// 不联网、不依赖账号。需要在 main() 里先调用 initializeLocalBridge() 激活，
/// 未激活时全部方法安全降级（单测因此仍能走 stub 行为）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path_provider/path_provider.dart';

import 'local_bridge.dart';

bool _initialized = false;
Directory? _root;
int _seq = 0;
final Map<String, HttpClient> _requests = {};

Directory get _mediaDir => Directory('${_root!.path}/media');

/// 激活原生本机空间。重复调用无副作用。
Future<void> initializeLocalBridge() async {
  if (_initialized) return;
  final base = await getApplicationSupportDirectory();
  _root = Directory('${base.path}/LifeNoteSpace');
  // 改名前原生端数据在 QuanziSpace，首次启动迁移到 LifeNoteSpace。
  // 目标已存在时保留两者（当作备份），避免合并冲突。
  final legacy = Directory('${base.path}/QuanziSpace');
  if (!await _root!.exists() && await legacy.exists()) {
    try {
      await legacy.rename(_root!.path);
    } catch (_) {
      try {
        await _root!.create(recursive: true);
        for (final entity
            in await legacy.list(recursive: true).toList()) {
          if (entity is File) {
            final dest = File('${_root!.path}/${entity.path.substring(legacy.path.length + 1)}');
            await dest.parent.create(recursive: true);
            await entity.copy(dest.path);
          }
        }
      } catch (_) {}
    }
  }
  await _root!.create(recursive: true);
  await _mediaDir.create(recursive: true);
  _initialized = true;
}

bool get available => _initialized;
bool get lanHostAvailable => false;

String _safeExt(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return 'bin';
  final ext = name.substring(dot + 1).toLowerCase();
  final safe = ext.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return safe.isEmpty ? 'bin' : safe;
}

Future<String> _storeBytes(List<int> bytes, String name) async {
  final ref =
      'l_${DateTime.now().microsecondsSinceEpoch}_${_seq++}.${_safeExt(name)}';
  await File('${_mediaDir.path}/$ref').writeAsBytes(bytes, flush: true);
  return ref;
}

Future<bool> _writeText(String name, String content) async {
  if (!_initialized) return false;
  try {
    final tmp = File('${_root!.path}/$name.tmp');
    await tmp.writeAsString(content, flush: true);
    await tmp.rename('${_root!.path}/$name');
    return true;
  } catch (_) {
    return false;
  }
}

Future<String> _readText(String name) async {
  if (!_initialized) return '';
  try {
    return await File('${_root!.path}/$name').readAsString();
  } catch (_) {
    return '';
  }
}

Future<List<LocalMediaRef>> pickMediaLocal({
  bool allowVideo = true,
  bool videoOnly = false,
  int maxCount = 9,
}) async {
  if (!_initialized) return const [];
  try {
    final files = await ImagePicker().pickMultipleMedia(limit: maxCount);
    final out = <LocalMediaRef>[];
    for (final x in files) {
      final mime = lookupMimeType(x.name) ?? 'application/octet-stream';
      final isVideo = mime.startsWith('video/');
      if (videoOnly && !isVideo) continue;
      if (!allowVideo && isVideo) continue;
      final bytes = await x.readAsBytes();
      final ref = await _storeBytes(bytes, x.name);
      out.add(
        LocalMediaRef(
          ref: ref,
          name: x.name,
          contentType: mime,
          sizeBytes: bytes.length,
          isVideo: isVideo,
          width: 0,
          height: 0,
        ),
      );
    }
    return out;
  } catch (_) {
    return const [];
  }
}

Future<List<int>?> readLocalMedia(String ref) async {
  if (!_initialized || ref.isEmpty || ref.contains('/') || ref.contains('\\')) {
    return null;
  }
  try {
    return await File('${_mediaDir.path}/$ref').readAsBytes();
  } catch (_) {
    return null;
  }
}

Future<String?> localMediaPath(String ref) async {
  if (!_initialized || ref.isEmpty || ref.contains('/') || ref.contains('\\')) {
    return null;
  }
  final file = File('${_mediaDir.path}/$ref');
  return await file.exists() ? file.path : null;
}

Future<List<LocalMediaRef>> pickAudioLocal() async {
  if (!_initialized) return const [];
  try {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
      withData: false,
    );
    final file = result?.files.singleOrNull;
    if (file == null) return const [];
    List<int>? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null || bytes.isEmpty) return const [];
    final ref = await _storeBytes(bytes, file.name);
    return [
      LocalMediaRef(
        ref: ref,
        name: file.name,
        contentType: lookupMimeType(file.name) ?? 'audio/mpeg',
        sizeBytes: bytes.length,
        isVideo: false,
        width: 0,
        height: 0,
      ),
    ];
  } catch (_) {
    return const [];
  }
}

Future<List<List<int>>> videoFrames(String ref, {int count = 6}) async =>
    const [];

Future<bool> saveNotesJson(String json) => _writeText('notes.json', json);

Future<String> readNotesJson() => _readText('notes.json');

Future<bool> saveDraftJson(String json) => _writeText('draft.json', json);

Future<String> readDraftJson() => _readText('draft.json');

Future<void> deleteDraftJson() async {
  if (!_initialized) return;
  try {
    await File('${_root!.path}/draft.json').delete();
  } catch (_) {}
}

Future<void> deleteLocalMedia(String ref) async {
  if (!_initialized || ref.isEmpty || ref.contains('/') || ref.contains('\\')) {
    return;
  }
  try {
    await File('${_mediaDir.path}/$ref').delete();
  } catch (_) {}
}

Future<List<Map<String, dynamic>>> listLocalMediaFiles() async {
  if (!_initialized) return const [];
  try {
    final out = <Map<String, dynamic>>[];
    for (final entity in _mediaDir.listSync(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      out.add({'ref': name, 'sizeBytes': await entity.length()});
    }
    return out;
  } catch (_) {
    return const [];
  }
}

/// 手机只作为家庭空间的客户端，不监听局域网端口。
Future<Map<String, dynamic>> startLanHost() async => const {
  'running': false,
  'error': '手机端请作为客户端连接家庭空间',
};

Future<Map<String, dynamic>> stopLanHost() async => const {'running': false};

Future<Map<String, dynamic>> lanHostStatus() async => const {'running': false};

Future<Map<String, dynamic>> rotateLanHostToken() async => const {
  'running': false,
  'error': '手机端请作为客户端连接家庭空间',
};

Future<Map<String, dynamic>> setLanShareScope({
  required String mode,
  required List<String> channels,
}) async => const {
  'running': false,
  'error': '手机端请作为客户端连接家庭空间',
};

Future<List<Map<String, dynamic>>> discoverLanHosts() async => const [];

Stream<void> libraryChangedStream() => const Stream.empty();

Future<LocalMediaRef?> importMediaBytes(List<int> bytes, String name) async {
  if (!_initialized) return null;
  try {
    final ref = await _storeBytes(bytes, name);
    return LocalMediaRef(
      ref: ref,
      name: name,
      contentType: lookupMimeType(name) ?? 'application/octet-stream',
      sizeBytes: bytes.length,
      isVideo: (lookupMimeType(name) ?? '').startsWith('video/'),
      width: 0,
      height: 0,
    );
  } catch (_) {
    return null;
  }
}

Future<Map<String, dynamic>> httpRequest({
  required String method,
  required String url,
  required Map<String, String> headers,
  required String body,
  int timeoutMs = 60000,
  String? requestId,
}) async {
  if (!_initialized) return {'error': '本机空间未就绪'};
  final id = requestId ?? DateTime.now().microsecondsSinceEpoch.toString();
  final client = HttpClient()..connectionTimeout = Duration(milliseconds: timeoutMs);
  _requests[id] = client;
  try {
    final uri = Uri.parse(url);
    final req = await client.openUrl(method.toUpperCase(), uri);
    headers.forEach((k, v) => req.headers.set(k, v));
    req.write(body);
    final resp = await req.close().timeout(Duration(milliseconds: timeoutMs));
    final text = await utf8.decoder.bind(resp).join();
    return {'status': resp.statusCode, 'body': text};
  } catch (e) {
    return {'error': e.toString()};
  } finally {
    _requests.remove(id);
    client.close(force: true);
  }
}

Future<void> cancelHttpRequest(String requestId) async {
  final client = _requests.remove(requestId);
  client?.close(force: true);
}

Future<bool> netOnline() async => true;

Stream<bool> netChangeStream() => const Stream.empty();
