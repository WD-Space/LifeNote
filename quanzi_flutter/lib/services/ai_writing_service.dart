/// AI 帮写 / AI 美化 / AI 标题：仿微信「小微」的发布文案助手。
/// 走现有 llmChat 通道（与内容审核共用，默认 glm-5.3-flash）。
/// 输出解析做了容错：剥 markdown 围栏、抓 JSON 数组/行列表。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../cloud_data.dart';
import '../cloud_health.dart';
import '../cloud_repo.dart';

class AiWritingService {
  AiWritingService._();

  static const _model = 'glm-5.3-flash';

  /// 是否可用（登录 + 云可达）。离线时入口置灰并提示。
  static bool get available => CloudRepo.available && !CloudHealth.unreachable;

  /// 帮写 3 条候选正文。失败抛异常（调用方 toast）。
  static Future<List<String>> suggestDrafts({
    String? title,
    String? content,
    List<String> tags = const [],
  }) async {
    final user = [
      if (title != null && title.isNotEmpty) '标题：$title',
      if (content != null && content.isNotEmpty) '已有内容：$content',
      if (tags.isNotEmpty) '话题：${tags.join(' ')}',
    ].join('\n');
    final text = await _chat(
      '你是生活社区「圈子」的文案助手。根据用户给出的信息写 3 条笔记正文候选：'
      '口语化、真诚、不夸张，每条 30~80 字，可以自然带 1 个话题标签。'
      '只输出 JSON 数组，格式：["文案1","文案2","文案3"]，不要任何解释。',
      user.isEmpty ? '帮我写一条日常分享的笔记正文，主题自拟' : user,
    );
    return parseList(text);
  }
  /// AI 美化：润色已有正文，保持原意与第一人称口吻。
  static Future<String> polish(String content) async {
    return _chat(
      '你是中文编辑。把用户给出的笔记正文润色一遍：修正错别字、让语句更通顺生动，'
      '保持原意、长度相近与第一人称口吻，不要添加表情符号。只输出润色后的正文，不要解释。',
      content,
    );
  }

  /// AI 标题：根据内容起一个吸引人但不标题党的标题。
  static Future<String> suggestTitle({
    String? title,
    String? content,
  }) async {
    final user = [
      if (title != null && title.isNotEmpty) '原标题：$title',
      if (content != null && content.isNotEmpty) '正文：$content',
    ].join('\n');
    return _chat(
      '你是生活社区「圈子」的起名助手。根据内容起 1 个笔记标题：'
      '15 字以内、有画面感、不标题党、不用感叹号堆叠。只输出标题本身。',
      user.isEmpty ? '帮我给一条日常分享笔记起个标题' : user,
    );
  }

  static Future<String> _chat(String system, String user) async {
    final res = await CloudData.llmChat({
      'model': _model,
      'messages': [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': user},
      ],
    });
    if (res['error'] != null) {
      throw StateError((res['error'] as Map)['message']?.toString() ?? 'AI 服务不可用');
    }
    final data = res['data'];
    final text = data is Map ? (data['text'] ?? '').toString() : '';
    if (text.trim().isEmpty) throw StateError('AI 没有返回内容');
    return text.trim();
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
