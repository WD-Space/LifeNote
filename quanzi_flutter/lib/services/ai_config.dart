/// 客户端自配置 AI：模型地址 / 密钥 / 模型名全部由用户在设置页填写。
/// 配置只存本机（Web 为 localStorage，壳内为 WKWebView 本地存储），不上传云端。
library;

import 'dart:convert';

import '../kv.dart';

/// 一个 OpenAI 兼容的 Chat Completions 服务预设。
class AiPreset {
  final String label;
  final String baseUrl;
  final String model;
  final String hint;

  const AiPreset({
    required this.label,
    required this.baseUrl,
    required this.model,
    required this.hint,
  });
}

/// 常用预设只填默认值，不替用户申请密钥、不内置任何平台 Key。
const List<AiPreset> kAiPresets = [
  AiPreset(
    label: 'OpenAI',
    baseUrl: 'https://api.openai.com/v1',
    model: 'gpt-4o-mini',
    hint: '需要自己的 API Key',
  ),
  AiPreset(
    label: 'DeepSeek',
    baseUrl: 'https://api.deepseek.com/v1',
    model: 'deepseek-chat',
    hint: '需要自己的 API Key',
  ),
  AiPreset(
    label: '通义千问',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    model: 'qwen-plus',
    hint: '需要自己的 API Key',
  ),
  AiPreset(
    label: '本地模型',
    baseUrl: 'http://127.0.0.1:11434/v1',
    model: 'qwen2.5:7b',
    hint: 'Ollama / LM Studio 等，密钥可留空',
  ),
  AiPreset(
    label: '自定义',
    baseUrl: '',
    model: '',
    hint: '任何 OpenAI 兼容接口',
  ),
];

class AiConfig {
  final String baseUrl;
  final String apiKey;
  final String model;
  final bool enabled;

  const AiConfig({
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.enabled = false,
  });

  static const storageKey = 'qz_ai_config_v1';

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        'enabled': enabled,
      };

  factory AiConfig.fromJson(Map<String, dynamic> j) => AiConfig(
        baseUrl: (j['baseUrl'] ?? '').toString(),
        apiKey: (j['apiKey'] ?? '').toString(),
        model: (j['model'] ?? '').toString(),
        enabled: (j['enabled'] as bool?) ?? true,
      );

  static AiConfig load() {
    final raw = kvGet(storageKey);
    if (raw == null || raw.isEmpty) return const AiConfig();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return AiConfig.fromJson(decoded);
      if (decoded is Map) {
        return AiConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return const AiConfig();
  }

  void save() => kvSet(storageKey, jsonEncode(toJson()));

  static void clear() => kvRemove(storageKey);

  /// 归一化地址：去尾斜杠，补全 /chat/completions 由调用方负责。
  String get normalizedBaseUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  /// 本地回环地址允许不填 Key（Ollama / LM Studio）。
  bool get isLocal {
    final host = Uri.tryParse(normalizedBaseUrl)?.host.toLowerCase() ?? '';
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '0.0.0.0' ||
        host == '::1' ||
        host == '[::1]';
  }

  bool get configured =>
      enabled &&
      normalizedBaseUrl.isNotEmpty &&
      model.trim().isNotEmpty &&
      (apiKey.trim().isNotEmpty || isLocal);

  /// 完整校验。返回 null 表示可用，否则返回给用户看的错误文案。
  String? validate() {
    if (normalizedBaseUrl.isEmpty) return '请填写 API 地址';
    final uri = Uri.tryParse(normalizedBaseUrl);
    if (uri == null || !uri.hasScheme) return 'API 地址格式不对，需以 http:// 或 https:// 开头';
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return 'API 地址只支持 http / https';
    }
    if (scheme == 'http' && !isLocal) {
      return '明文 http 只可用于本机地址；公网服务请用 https，避免密钥泄露';
    }
    if (model.trim().isEmpty) return '请填写模型名称';
    if (apiKey.trim().isEmpty && !isLocal) return '请填写 API Key（本机模型可留空）';
    return null;
  }

  String get displayName {
    if (model.trim().isNotEmpty) return model.trim();
    return normalizedBaseUrl.isEmpty ? '未配置' : normalizedBaseUrl;
  }
}
