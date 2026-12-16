/// AI 帮写 / AI 美化 / AI 标题：发布页文案助手。
/// 能力完全来自客户端自配置的 OpenAI 兼容模型，不经过任何平台大模型。
/// 输出解析做了容错：剥 markdown 围栏、抓 JSON 数组/行列表。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'ai_client.dart';
import 'ai_config.dart';

export 'ai_client.dart' show AiCancelToken, AiCancelledException;

class AiWritingService {
  AiWritingService._();

  /// 是否可用：用户在设置里填了自己的模型且校验通过。
  static bool get available => AiConfig.load().configured;

  /// 统一错误文案：剥掉 Dart 异常前缀，并把常见配置错误翻译成可照做的提示。
  static String friendlyError(Object e) {
    var msg = e.toString().replaceFirst(
        RegExp(r'^(?:Bad state:\s*|\w+(?:Error|Exception):\s*)'), '');
    final lower = msg.toLowerCase();
    if (msg.contains('尚未配置') ||
        msg.contains('未配置') ||
        msg.contains('请先配置')) {
      return '还没配置 AI。请到 设置 → AI 能力，填写你自己的 API 地址、密钥和模型名。';
    }
    if (lower.contains('401') ||
        lower.contains('unauthorized') ||
        lower.contains('invalid api key') ||
        lower.contains('invalid_api_key') ||
        lower.contains('authentication')) {
      return 'API Key 不正确或已过期，请到 设置 → AI 能力 检查密钥。';
    }
    if (lower.contains('404') ||
        lower.contains('model') && lower.contains('not found')) {
      return '模型名不正确：当前服务没有这个模型，请到 设置 → AI 能力 修改模型名。';
    }
    if (lower.contains('cors') ||
        lower.contains('failed to fetch') ||
        lower.contains('networkerror')) {
      return '浏览器直连模型服务被 CORS 拦截。请在 macOS 客户端使用，'
          '或让模型服务允许跨域访问。';
    }
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return '模型服务响应超时，请检查网络或换个更快的模型。';
    }
    if (lower.contains('429') || lower.contains('rate limit')) {
      return '模型服务调用太频繁或额度不足，请稍后再试。';
    }
    return msg;
  }

  /// 帮写 3 条候选正文。失败抛异常（调用方 toast）。
  static Future<List<String>> suggestDrafts({
    String? title,
    String? content,
    List<String> tags = const [],
    AiCancelToken? cancelToken,
  }) async {
    final user = [
      if (title != null && title.isNotEmpty) '标题：$title',
      if (content != null && content.isNotEmpty) '已有内容：$content',
      if (tags.isNotEmpty) '话题：${tags.join(' ')}',
    ].join('\n');
    final text = await _chat(
      '你是生活社区「生活笔记」的文案助手。根据用户给出的信息写 3 条笔记正文候选：'
      '口语化、真诚、不夸张，每条 30~80 字，可以自然带 1 个话题标签。'
      '只输出 JSON 数组，格式：["文案1","文案2","文案3"]，不要任何解释。',
      user.isEmpty ? '帮我写一条日常分享的笔记正文，主题自拟' : user,
      cancelToken: cancelToken,
    );
    return parseList(text);
  }

  /// AI 美化：润色已有正文，保持原意与第一人称口吻。
  static Future<String> polish(String content, {AiCancelToken? cancelToken}) async {
    return _chat(
      '你是中文编辑。把用户给出的笔记正文润色一遍：修正错别字、让语句更通顺生动，'
      '保持原意、长度相近与第一人称口吻，不要添加表情符号。只输出润色后的正文，不要解释。',
      content,
      cancelToken: cancelToken,
    );
  }

  /// AI 标题：根据内容起一个吸引人但不标题党的标题。
  static Future<String> suggestTitle({
    String? title,
    String? content,
    AiCancelToken? cancelToken,
  }) async {
    final user = [
      if (title != null && title.isNotEmpty) '原标题：$title',
      if (content != null && content.isNotEmpty) '正文：$content',
    ].join('\n');
    return _chat(
      '你是生活社区「生活笔记」的起名助手。根据内容起 1 个笔记标题：'
      '15 字以内、有画面感、不标题党、不用感叹号堆叠。只输出标题本身。',
      user.isEmpty ? '帮我给一条日常分享笔记起个标题' : user,
      cancelToken: cancelToken,
    );
  }

  /// 连通性测试：用当前配置发一条极短对话。
  static Future<String> testConnection(
    AiConfig config, {
    AiCancelToken? cancelToken,
  }) async {
    final issue = config.validate();
    if (issue != null) throw StateError(issue);
    final res = await aiChat(
      config: config,
      messages: const [
        {'role': 'system', 'content': '只回复 OK 两个字母，不要其他内容。'},
        {'role': 'user', 'content': '测试连接'},
      ],
      temperature: 0,
      cancelToken: cancelToken,
    );
    if (res.error != null) throw StateError(res.error!);
    return res.text!;
  }

  static Future<String> _chat(
    String system,
    String user, {
    AiCancelToken? cancelToken,
  }) async {
    final config = AiConfig.load();
    if (!config.configured) {
      throw StateError('尚未配置 AI 模型：请到 设置 → AI 能力 配置自己的模型');
    }
    final res = await aiChat(
      config: config,
      messages: [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': user},
      ],
      cancelToken: cancelToken,
    );
    if (res.error != null) throw StateError(res.error!);
    return res.text!;
  }

  /// 解析模型输出的候选列表：JSON 数组优先，退化为按行去装饰。
  @visibleForTesting
  static List<String> parseList(String raw) {
    var t = raw.trim();
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(t);
    if (fence != null) t = fence.group(1)!.trim();
    final start = t.indexOf('[');
    final end = t.lastIndexOf(']');
    if (start >= 0 && end > start) {
      try {
        final j = jsonDecode(t.substring(start, end + 1));
        if (j is List) {
          final out = j
              .map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (out.isNotEmpty) return out;
        }
      } catch (_) {}
    }
    // 行兜底：去掉序号/引号装饰
    final lines = t
        .split('\n')
        .map((l) => l
            .trim()
            .replaceFirst(RegExp(r'^\d+[\.、\)]\s*'), '')
            .replaceFirst(RegExp(r'^[-·*]\s*'), '')
            .replaceAll(RegExp(r'^["「]|["」]$'), '')
            .trim())
        .where((l) => l.length >= 6)
        .take(5)
        .toList();
    return lines;
  }
}
