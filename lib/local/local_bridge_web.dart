/// Web 实现：运行时探测壳注入的 window.LifeNoteBridge。
/// 浏览器里该对象不存在 → available = false，全部方法安全降级。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js_interop';

import 'local_bridge.dart';

@JS('LifeNoteBridge')
external _Bridge? get _qb;

@JS('LifeNoteBridge')
extension type _Bridge._(JSObject _) implements JSObject {
  external JSPromise<JSString> call(JSString method, JSString payloadJson);
}

bool get available => _qb != null;
bool get lanHostAvailable => _qb != null;

Future<void> initializeLocalBridge() async {}

Future<Map<String, dynamic>> _call(String method,
    [Map<String, dynamic> payload = const {}]) async {
  final b = _qb;
  if (b == null) throw StateError('本地桥不可用');
  final raw = await b.call(method.toJS, jsonEncode(payload).toJS).toDart;
  return jsonDecode(raw.toDart) as Map<String, dynamic>;
}

Future<List<LocalMediaRef>> pickMediaLocal(
    {bool allowVideo = true, bool videoOnly = false, int maxCount = 9}) async {
  if (!available) return const [];
  try {
    final res = await _call('pickMediaLocal', {
      'allowVideo': allowVideo,
      'videoOnly': videoOnly,
      'maxCount': maxCount,
    });
    final items = res['items'];
    if (items is! List) return const [];
    return items
        .map((e) => LocalMediaRef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  } catch (_) {
    return const [];
  }
}

Future<String?> localMediaPath(String ref) async => null;
Future<List<LocalMediaRef>> pickAudioLocal() async {
  if (!available) return const [];
  try {
    final res = await _call('pickAudioLocal');
    final items = res['items'];
    if (items is! List) return const [];
    return items
        .map((e) => LocalMediaRef.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  } catch (_) {
    return const [];
  }
}

Future<List<int>?> readLocalMedia(String ref) async {
  if (!available || ref.isEmpty) return null;
  try {
    // 4MB 一段，避免超大视频一次性传 base64 卡住 JS 桥。
    const chunk = 4 * 1024 * 1024;
    final out = <int>[];
    var offset = 0;
    while (true) {
      final res = await _call('readMediaBase64', {
        'ref': ref,
        'offset': offset,
        'length': chunk,
      });
      if (res['error'] != null) return null;
      final data = const Base64Decoder().convert((res['data'] ?? '') as String);
      out.addAll(data);
      if ((res['eof'] as bool?) ?? true) break;
      offset = out.length;
    }
    return out;
  } catch (_) {
    return null;
  }
}

Future<List<List<int>>> videoFrames(String ref, {int count = 6}) async {
  if (!available || ref.isEmpty) return const [];
  try {
    final res = await _call('videoFrames', {'ref': ref, 'count': count});
    final frames = res['frames'];
    if (frames is! List) return const [];
    return frames
        .map((e) => const Base64Decoder().convert(e as String))
        .toList();
  } catch (_) {
    return const [];
  }
}

Future<bool> saveNotesJson(String json) async {
  if (!available) return false;
  try {
    final res = await _call('saveNotes', {'json': json});
    return res['error'] == null;
  } catch (_) {
    return false;
  }
}

Future<String> readNotesJson() async {
  if (!available) return '';
  try {
    final res = await _call('readNotes');
    return (res['json'] ?? '') as String;
  } catch (_) {
    return '';
  }
}

Future<bool> saveDraftJson(String json) async {
  if (!available) return false;
  try {
    final res = await _call('saveDraft', {'json': json});
    return res['ok'] == true;
  } catch (_) {
    return false;
  }
}

Future<String> readDraftJson() async {
  if (!available) return '';
  try {
    final res = await _call('readDraft');
    return (res['json'] ?? '') as String;
  } catch (_) {
    return '';
  }
}

Future<void> deleteDraftJson() async {
  if (!available) return;
  try {
    await _call('deleteDraft');
  } catch (_) {}
}

Future<void> deleteLocalMedia(String ref) async {
  if (!available || ref.isEmpty) return;
  try {
    await _call('deleteMedia', {'ref': ref});
  } catch (_) {}
}

Future<List<Map<String, dynamic>>> listLocalMediaFiles() async {
  if (!available) return const [];
  try {
    final res = await _call('listMediaFiles');
    final files = res['files'];
    if (files is! List) return const [];
    return files.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) { return const []; }
}

Future<Map<String, dynamic>> startLanHost() async {
  if (!available) return {'running': false, 'error': '本地桥不可用'};
  try {
    return await _call('lanHostStart');
  } catch (e) {
    return {'running': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> stopLanHost() async {
  if (!available) return {'running': false};
  try {
    return await _call('lanHostStop');
  } catch (e) {
    return {'running': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> lanHostStatus() async {
  if (!available) return {'running': false};
  try {
    return await _call('lanHostStatus');
  } catch (e) {
    return {'running': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> rotateLanHostToken() async {
  if (!available) return {'running': false, 'error': '本地桥不可用'};
  try {
    return await _call('lanHostRotateToken');
  } catch (e) {
    return {'running': false, 'error': e.toString()};
  }
}

Future<Map<String, dynamic>> setLanShareScope({
  required String mode,
  required List<String> channels,
}) async {
  if (!available) return {'running': false, 'error': '本地桥不可用'};
  try {
    return await _call('lanHostSetScope', {
      'mode': mode,
      'channels': channels,
    });
  } catch (e) {
    return {'running': false, 'error': e.toString()};
  }
}

Future<List<Map<String, dynamic>>> discoverLanHosts() async {
  if (!available) return const [];
  try {
    final res = await _call('lanDiscoverHosts');
    final hosts = res['hosts'];
    if (hosts is! List) return const [];
    return hosts
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  } catch (_) {
    return const [];
  }
}

/// 壳在局域网客户端写入主机后推送 qz-library-changed 事件。
Stream<void> libraryChangedStream() =>
    html.document.on['qz-library-changed'].map<void>((_) {});

Future<LocalMediaRef?> importMediaBytes(List<int> bytes, String name) async {
  if (!available) return null;
  try {
    final res = await _call('importMedia', {
      'base64': base64Encode(bytes),
      'name': name,
    });
    if (res['error'] != null || res['ref'] == null) return null;
    return LocalMediaRef.fromJson(res);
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
  if (!available) return {'error': '本地桥不可用'};
  try {
    return await _call('httpRequest', {
      'method': method,
      'url': url,
      'headers': headers,
      'body': body,
      'timeoutMs': timeoutMs,
      if (requestId != null) 'requestId': requestId,
    });
  } catch (e) {
    return {'error': e.toString().replaceFirst(RegExp(r'^.*?:\s*'), '')};
  }
}

Future<void> cancelHttpRequest(String requestId) async {
  if (!available) return;
  try {
    await _call('cancelHttpRequest', {'requestId': requestId});
  } catch (_) {
    // 请求可能已经结束；取消失败不影响页面恢复可操作状态。
  }
}

Future<bool> netOnline() async {
  if (!available) return true;
  try {
    final res = await _call('netStatus');
    return (res['online'] as bool?) ?? true;
  } catch (_) {
    return true;
  }
}

/// 壳的网络监听推送 qz-net 自定义事件（Swift NWPathMonitor）。
Stream<bool> netChangeStream() => html.document.on['qz-net'].map((e) {
      final detail = e is html.CustomEvent ? e.detail : null;
      return detail is bool ? detail : true;
    });
