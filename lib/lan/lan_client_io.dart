import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<Map<String, dynamic>> request({
  required String baseUrl,
  required String path,
  String token = '',
}) async {
  final trimmed = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  if (trimmed.isEmpty || !trimmed.startsWith('http')) {
    return {'_status': 0, 'error': '地址应以 http:// 开头'};
  }
  final uri = Uri.tryParse('$trimmed$path');
  if (uri == null || uri.host.isEmpty) {
    return {'_status': 0, 'error': '地址格式不正确'};
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..idleTimeout = const Duration(seconds: 8);
  try {
    final req = await client.getUrl(uri);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (token.trim().isNotEmpty) {
      req.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${token.trim()}',
      );
    }
    final response = await req.close();
    final body = await utf8.decoder.bind(response).join();
    final decoded = jsonDecode(body);
    final result = decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{'data': decoded};
    result['_status'] = response.statusCode;
    return result;
  } on SocketException catch (e) {
    return {'_status': 0, 'error': '无法连接主机：${e.message}'};
  } on TimeoutException {
    return {'_status': 0, 'error': '连接超时，请确认手机与 Mac 在同一 Wi-Fi'};
  } catch (e) {
    return {'_status': 0, 'error': '读取家庭空间失败：$e'};
  } finally {
    client.close(force: true);
  }
}

Future<List<int>?> downloadMedia({
  required String baseUrl,
  required String ref,
  required String token,
}) async {
  final trimmed = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  final uri = Uri.tryParse('$trimmed/api/v1/media/${Uri.encodeComponent(ref)}');
  if (uri == null || uri.host.isEmpty || token.trim().isEmpty) return null;
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 20);
  try {
    final req = await client.getUrl(uri);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${token.trim()}');
    final response = await req.close();
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    return await response.fold<List<int>>(<int>[], (out, chunk) {
      out.addAll(chunk);
      return out;
    });
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<Map<String, dynamic>> publishPost({
  required String baseUrl,
  required String token,
  required Map<String, dynamic> post,
}) async {
  final trimmed = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  final uri = Uri.tryParse('$trimmed/api/v1/posts');
  if (uri == null || uri.host.isEmpty || token.trim().isEmpty) {
    return {'_status': 0, 'error': '主机地址或令牌无效'};
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 20);
  try {
    final req = await client.postUrl(uri);
    req.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer ${token.trim()}')
      ..set(HttpHeaders.contentTypeHeader, 'application/json; charset=utf-8')
      ..set(HttpHeaders.acceptHeader, 'application/json');
    req.write(jsonEncode(post));
    final response = await req.close();
    final body = await utf8.decoder.bind(response).join();
    final decoded = jsonDecode(body);
    final result = decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{'data': decoded};
    result['_status'] = response.statusCode;
    return result;
  } catch (e) {
    return {'_status': 0, 'error': '发布失败：$e'};
  } finally {
    client.close(force: true);
  }
}

Future<Map<String, dynamic>> uploadMedia({
  required String baseUrl,
  required String token,
  required String name,
  required String contentType,
  required Stream<List<int>> bytes,
  required int length,
  required void Function(int sent, int total) onProgress,
  required void Function(void Function() cancel) onCancelReady,
}) async {
  if (length <= 0 || length > 16 * 1024 * 1024) {
    return {'_status': 413, 'error': '单个媒体需小于 16 MB'};
  }
  final trimmed = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
  final uri = Uri.tryParse('$trimmed/api/v1/media');
  if (uri == null || uri.host.isEmpty || token.trim().isEmpty) {
    return {'_status': 0, 'error': '主机地址或令牌无效'};
  }
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..idleTimeout = const Duration(seconds: 45);
  onCancelReady(() => client.close(force: true));
  try {
    final req = await client.postUrl(uri);
    req.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer ${token.trim()}')
      ..set(HttpHeaders.contentTypeHeader, contentType)
      ..set(HttpHeaders.contentLengthHeader, length.toString());
    req.headers.set('X-File-Name', Uri.encodeComponent(name));
    var sent = 0;
    await req.addStream(
      bytes.map((chunk) {
        sent += chunk.length;
        onProgress(sent, length);
        return chunk;
      }),
    );
    final response = await req.close();
    final body = await utf8.decoder.bind(response).join();
    final decoded = jsonDecode(body);
    final result = decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{'data': decoded};
    result['_status'] = response.statusCode;
    return result;
  } catch (e) {
    return {'_status': 0, 'error': '媒体上传失败：$e'};
  } finally {
    client.close(force: true);
  }
}
