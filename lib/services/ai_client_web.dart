/// Web 实现：壳内走原生桥；纯浏览器走 HttpRequest（受目标服务 CORS 限制）。
library;

import 'dart:async';
import 'dart:html' as html;

import '../local/local_bridge.dart' as lb;
import 'ai_client.dart';

int _aiRequestSeq = 0;

Future<AiHttpResult> post({
  required String url,
  required Map<String, String> headers,
  required String body,
  AiCancelToken? cancelToken,
}) async {
  if (lb.localBridgeAvailable) {
    // 原生壳每个请求带独立 id，停止时按 id 取消 URLSession。
    final requestId = 'ai_${DateTime.now().microsecondsSinceEpoch}_${_aiRequestSeq++}';
    cancelToken?.registerCancel(() => lb.cancelHttpRequest(requestId));
    final res = await lb.httpRequest(
      method: 'POST',
      url: url,
      headers: headers,
      body: body,
      timeoutMs: 60000,
      requestId: requestId,
    );
    final error = res['error'];
    if (error != null) {
      final text = error.toString().replaceFirst(RegExp(r'^\w+Error:\s*'), '');
      return AiHttpResult(error: text);
    }
    return AiHttpResult(
      status: (res['status'] as num?)?.toInt() ?? 0,
      body: (res['body'] ?? '').toString(),
    );
  }

  // 浏览器直连：保留 request 句柄，停止时 abort；静态 request() 无法取消。
  final req = html.HttpRequest()
    ..open('POST', url)
    ..responseType = 'text';
  headers.forEach(req.setRequestHeader);
  final done = Completer<AiHttpResult>();

  void finish(AiHttpResult result) {
    if (!done.isCompleted) done.complete(result);
  }

  req.onLoad.listen((_) {
    finish(AiHttpResult(status: req.status ?? 0, body: req.responseText ?? ''));
  });
  req.onError.listen((e) {
    if (cancelToken?.isCancelled ?? false) {
      finish(const AiHttpResult(error: aiCancelledMessage));
      return;
    }
    final raw = e.toString();
    if (raw.contains('CORS') ||
        raw.contains('Failed to fetch') ||
        raw.contains('NetworkError') ||
        raw.contains('ProgressEvent')) {
      finish(const AiHttpResult(
        error: '浏览器直连模型服务被 CORS 拦截。请在 macOS 客户端使用，'
            '或给模型服务开启跨域访问。',
      ));
      return;
    }
    finish(AiHttpResult(error: raw.replaceFirst(RegExp(r'^\w+Error:\s*'), '')));
  });
  req.onAbort.listen((_) {
    finish(const AiHttpResult(error: aiCancelledMessage));
  });
  cancelToken?.registerCancel(() {
    if (req.readyState != html.HttpRequest.DONE) req.abort();
  });

  try {
    req.send(body);
  } catch (e) {
    finish(AiHttpResult(error: e.toString().replaceFirst(RegExp(r'^\w+Error:\s*'), '')));
  }
  return done.future;
}
