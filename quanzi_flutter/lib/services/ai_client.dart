/// 客户端自配置 AI 的对话通道：OpenAI 兼容 Chat Completions。
/// macOS 壳走原生 HTTP 桥绕开 CORS；浏览器直连，失败时给明确提示。
library;

import 'dart:convert';

import 'ai_client_stub.dart' if (dart.library.js_interop) 'ai_client_web.dart' as impl;
import 'ai_config.dart';

/// 一次 HTTP 结果；error 非空表示传输层失败。
class AiHttpResult {
  final int status;
  final String body;
  final String? error;

  const AiHttpResult({this.status = 0, this.body = '', this.error});
}

class AiChatResult {
  final String? text;
  final String? error;

  const AiChatResult({this.text, this.error});

  bool get ok => error == null && text != null && text!.trim().isNotEmpty;
}

/// 用用户自己的配置发起一次对话。不经过任何平台大模型服务。
Future<AiChatResult> aiChat({
  required AiConfig config,
  required List<Map<String, String>> messages,
  double temperature = 0.7,
}) async {
  final issue = config.validate();
  if (issue != null) return AiChatResult(error: issue);

  final uri = Uri.parse('${config.normalizedBaseUrl}/chat/completions');
  final headers = <String, String>{
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };
  if (config.apiKey.trim().isNotEmpty) {
    headers['Authorization'] = 'Bearer ${config.apiKey.trim()}';
  }
  final body = jsonEncode({
    'model': config.model.trim(),
    'messages': messages,
    'temperature': temperature,
    'stream': false,
  });

  final res = await impl.post(url: uri.toString(), headers: headers, body: body);
  if (res.error != null) return AiChatResult(error: res.error);
  if (res.status < 200 || res.status >= 300) {
    return AiChatResult(error: _errorFromBody(res.body, res.status));
  }
  final text = _textFromBody(res.body);
  if (text == null || text.trim().isEmpty) {
    return AiChatResult(error: '模型没有返回内容，请检查模型名是否正确');
  }
  return AiChatResult(text: text.trim());
}

/// 兼容 choices[0].message.content / delta.content / 纯文本。
String? _textFromBody(String raw) {
  if (raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return raw;
    final choices = decoded['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map) {
        final message = first['message'] ?? first['delta'];
        final content = message is Map ? message['content'] : null;
        if (content is String) return content;
        if (content is List) {
          return content
              .map((e) => e is Map ? (e['text'] ?? '').toString() : e.toString())
              .join()
              .trim();
        }
      }
    }
    final error = decoded['error'];
    if (error != null) {
      return null; // 交给 _errorFromBody
    }
    return (decoded['text'] ?? '').toString();
  } catch (_) {
    return raw;
  }
}

String _errorFromBody(String raw, int status) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      final e = decoded['error'];
      if (e is Map) {
        return (e['message'] ?? e['type'] ?? '').toString().isEmpty
            ? 'HTTP $status'
            : e['message'].toString();
      }
      if (e != null) return e.toString();
      final m = decoded['message'];
      if (m != null) return m.toString();
    }
  } catch (_) {}
  final brief = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  return 'HTTP $status${brief.isEmpty ? '' : '：$brief'}';
}
