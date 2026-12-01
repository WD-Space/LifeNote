/// Web 实现：壳内走原生桥；纯浏览器走 HttpRequest（受目标服务 CORS 限制）。
library;

import 'dart:html' as html;

import '../local/local_bridge.dart' as lb;
import 'ai_client.dart';

Future<AiHttpResult> post({
  required String url,
  required Map<String, String> headers,
  required String body,
}) async {
  if (lb.localBridgeAvailable) {
    final res = await lb.httpRequest(
      method: 'POST',
      url: url,
      headers: headers,
      body: body,
      timeoutMs: 60000,
    );
    final error = res['error'];
    if (error != null) {
      return AiHttpResult(error: error.toString().replaceFirst(RegExp(r'^\w+Error:\s*'), ''));
    }
    return AiHttpResult(
      status: (res['status'] as num?)?.toInt() ?? 0,
      body: (res['body'] ?? '').toString(),
    );
  }

  try {
    final req = await html.HttpRequest.request(
      url,
      method: 'POST',
      requestHeaders: headers,
      sendData: body,
      responseType: 'text',
    );
    return AiHttpResult(status: req.status ?? 0, body: req.responseText ?? '');
  } catch (e) {
    final raw = e.toString();
    if (raw.contains('CORS') ||
        raw.contains('Failed to fetch') ||
        raw.contains('NetworkError') ||
        raw.contains('ProgressEvent')) {
      return const AiHttpResult(
        error: '浏览器直连模型服务被 CORS 拦截。请在 macOS 客户端使用，'
            '或给模型服务开启跨域访问。',
      );
    }
    return AiHttpResult(error: raw.replaceFirst(RegExp(r'^\w+Error:\s*'), ''));
  }
}
