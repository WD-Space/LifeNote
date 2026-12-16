/// 非 Web（VM 单测）实现：不发真实请求。
library;

import 'ai_client.dart';

Future<AiHttpResult> post({
  required String url,
  required Map<String, String> headers,
  required String body,
  AiCancelToken? cancelToken,
}) async =>
    const AiHttpResult(error: '当前平台不支持客户端 AI 请求');
