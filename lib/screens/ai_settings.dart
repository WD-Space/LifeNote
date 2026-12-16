import 'package:flutter/material.dart';

import '../app_state.dart';
import '../services/ai_config.dart';
import '../services/ai_writing_service.dart';
import '../theme.dart';
import '../widgets/q_dialog.dart';

/// 客户端自配置 AI：地址 / 密钥 / 模型全部由用户填写，平台不提供也不代管。
class AiSettings extends StatefulWidget {
  const AiSettings({super.key});

  @override
  State<AiSettings> createState() => _AiSettingsState();
}

class _AiSettingsState extends State<AiSettings> {
  final _baseCtl = TextEditingController();
  final _keyCtl = TextEditingController();
  final _modelCtl = TextEditingController();

  bool _enabled = true;
  bool _obscure = true;
  bool _testing = false;
  AiCancelToken? _testToken;
  String? _testResult;
  bool _testOk = false;
  int? _presetIndex;

  void _stopTest() {
    _testToken?.cancel();
    setState(() {
      _testing = false;
      _testToken = null;
      _testResult = null;
    });
    appState.showToast('已停止测试');
  }

  @override
  void initState() {
    super.initState();
    final cfg = AiConfig.load();
    _baseCtl.text = cfg.baseUrl;
    _keyCtl.text = cfg.apiKey;
    _modelCtl.text = cfg.model;
    // 首次配置默认启用，避免填完地址还要回来手动打开开关。
    _enabled = cfg.enabled || !cfg.configured;
    final preset = kAiPresets.indexWhere(
        (p) => p.baseUrl == cfg.normalizedBaseUrl && p.model == cfg.model);
    _presetIndex = cfg.normalizedBaseUrl.isEmpty ? null : (preset >= 0 ? preset : null);
  }

  @override
  void dispose() {
    _baseCtl.dispose();
    _keyCtl.dispose();
    _modelCtl.dispose();
    super.dispose();
  }

  AiConfig _current() => AiConfig(
        enabled: _enabled,
        baseUrl: _baseCtl.text.trim(),
        apiKey: _keyCtl.text.trim(),
        model: _modelCtl.text.trim(),
      );

  void _applyPreset(int index) {
    final p = kAiPresets[index];
    setState(() {
      _presetIndex = index;
      _baseCtl.text = p.baseUrl;
      _modelCtl.text = p.model;
      // 换服务商时清空旧 Key，避免把 A 家密钥发给 B 家。
      _keyCtl.clear();
      _testResult = null;
    });
  }

  Future<void> _save() async {
    final cfg = _current();
    final issue = cfg.validate();
    if (issue != null) {
      await qAlert(context, title: '还不能保存', message: issue, icon: Icons.info_outline_rounded);
      return;
    }
    cfg.save();
    if (!mounted) return;
    appState.showToast('AI 配置已保存到本机');
    appState.pop();
  }

  Future<void> _test() async {
    final cfg = _current();
    final issue = cfg.validate();
    if (issue != null) {
      setState(() {
        _testOk = false;
        _testResult = issue;
      });
      return;
    }
    final token = AiCancelToken();
    setState(() {
      _testing = true;
      _testToken = token;
      _testResult = null;
    });
    try {
      final reply = await AiWritingService.testConnection(cfg, cancelToken: token);
      if (!mounted) return;
      setState(() {
        _testOk = true;
        _testResult = '连接成功，模型回复：${reply.isEmpty ? '（空）' : reply}';
      });
    } on AiCancelledException {
      // 主动停止，不显示错误。
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testOk = false;
        _testResult = AiWritingService.friendlyError(e);
      });
    } finally {
      if (mounted && identical(_testToken, token)) {
        setState(() {
          _testing = false;
          _testToken = null;
        });
      }
    }
  }

  Future<void> _clear() async {
    final ok = await qConfirm(
      context,
      title: '清除 AI 配置',
      message: '本机保存的地址、密钥和模型名会被删除，发布页的 AI 功能将停用。',
      confirmText: '清除',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    AiConfig.clear();
    setState(() {
      _baseCtl.clear();
      _keyCtl.clear();
      _modelCtl.clear();
      _enabled = true;
      _presetIndex = null;
      _testResult = null;
    });
    appState.showToast('已清除本机 AI 配置');
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required String hint,
    bool obscure = false,
    Widget? suffix,
    TextInputType keyboard = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: kSpace3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: kFontSm, fontWeight: FontWeight.w600, color: kText)),
          const SizedBox(height: kSpace2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: kSpace3),
            decoration: BoxDecoration(
              color: kBg,
              borderRadius: BorderRadius.circular(kRadiusXs),
              border: Border.all(color: kLine),
            ),
            child: TextField(
              controller: controller,
              obscureText: obscure && _obscure,
              keyboardType: keyboard,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) {
                if (_testResult != null) setState(() => _testResult = null);
              },
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: kPlaceholder, fontSize: kFontSm),
                border: InputBorder.none,
                isDense: true,
                suffixIcon: suffix,
              ),
              style: const TextStyle(fontSize: kFontSm, color: kText),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, 'AI 能力', showBack: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(kSpace4, kSpace3, kSpace4, kSpace8),
        children: [
          Container(
            padding: const EdgeInsets.all(kSpace4),
            decoration: BoxDecoration(
              color: kBrandSoft,
              borderRadius: BorderRadius.circular(kRadiusMd),
              border: Border.all(color: kBrand.withValues(alpha: 0.20)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.auto_awesome_rounded, color: kBrand, size: 22),
                const SizedBox(width: kSpace3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('用你自己的模型',
                          style: TextStyle(
                              fontSize: kFontBody,
                              fontWeight: FontWeight.bold,
                              color: kText)),
                      SizedBox(height: 4),
                      Text('智能标题 / AI 帮写 / AI 美化都走这里配置的模型。'
                          '地址、密钥只保存在本机应用数据，不会上传到生活笔记服务器。',
                          style: TextStyle(
                              fontSize: kFontXs, color: kSub, height: 1.6)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: kSpace4),
          const Text('选择服务商',
              style: TextStyle(
                  fontSize: kFontBody, fontWeight: FontWeight.bold, color: kText)),
          const SizedBox(height: kSpace2),
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            children: [
              for (var i = 0; i < kAiPresets.length; i++)
                QPressable(
                  onTap: () => _applyPreset(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: kSpace3, vertical: kSpace2),
                    decoration: BoxDecoration(
                      color: _presetIndex == i ? kBrand : Colors.white,
                      borderRadius: BorderRadius.circular(kRadiusLg),
                      border: Border.all(
                          color: _presetIndex == i ? kBrand : kLine),
                    ),
                    child: Text(kAiPresets[i].label,
                        style: TextStyle(
                            fontSize: kFontSm,
                            fontWeight: _presetIndex == i
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: _presetIndex == i ? Colors.white : kSub)),
                  ),
                ),
            ],
          ),
          if (_presetIndex != null)
            Padding(
              padding: const EdgeInsets.only(top: kSpace2),
              child: Text(kAiPresets[_presetIndex!].hint,
                  style: const TextStyle(fontSize: kFontXs, color: kSub)),
            ),
          Container(
            margin: const EdgeInsets.only(top: kSpace4),
            padding: const EdgeInsets.all(kSpace4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(kRadiusMd),
              border: Border.all(color: kLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('启用 AI 功能',
                          style: TextStyle(
                              fontSize: kFontBody,
                              fontWeight: FontWeight.bold,
                              color: kText)),
                    ),
                    Transform.scale(
                      scale: 0.86,
                      child: Switch(
                        value: _enabled,
                        activeThumbColor: Colors.white,
                        activeTrackColor: kBrand,
                        inactiveThumbColor: Colors.white,
                        inactiveTrackColor: const Color(0xFFE3E3E6),
                        onChanged: (v) => setState(() => _enabled = v),
                      ),
                    ),
                  ],
                ),
                _field(
                  label: 'API 地址（OpenAI 兼容）',
                  controller: _baseCtl,
                  hint: 'https://api.example.com/v1',
                  keyboard: TextInputType.url,
                ),
                _field(
                  label: 'API Key',
                  controller: _keyCtl,
                  hint: '本机模型可留空；其他服务填自己的密钥',
                  obscure: true,
                  suffix: IconButton(
                    icon: Icon(
                        _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        size: 18,
                        color: kSub),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                _field(
                  label: '模型名称',
                  controller: _modelCtl,
                  hint: '例如 gpt-4o-mini / deepseek-chat / qwen-plus',
                ),
                const SizedBox(height: kSpace4),
          QPrimaryButton(
            _testing ? '停止测试' : '测试连接',
            onTap: _testing ? _stopTest : _test,
            expand: true,
          ),
                if (_testResult != null)
                  Padding(
                    padding: const EdgeInsets.only(top: kSpace3),
                    child: Container(
                      padding: const EdgeInsets.all(kSpace3),
                      decoration: BoxDecoration(
                        color: _testOk
                            ? const Color(0xFFF0FAF4)
                            : const Color(0xFFFFF2F2),
                        borderRadius: BorderRadius.circular(kRadiusXs),
                      ),
                      child: Text(_testResult!,
                          style: TextStyle(
                              fontSize: kFontXs,
                              color: _testOk ? const Color(0xFF178643) : kBrand2,
                              height: 1.6)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: kSpace4),
          QPrimaryButton('保存配置', onTap: _save, expand: true),
          const SizedBox(height: kSpace2),
          Center(
            child: QPressable(
              onTap: _clear,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: kSpace2),
                child: Text('清除本机配置',
                    style: TextStyle(fontSize: kFontSm, color: kBrand2)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
