// AI 文案服务测试：模型输出解析的容错（JSON 数组 / 围栏 / 行列表）。
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/services/ai_config.dart';
import 'package:quanzi_flutter/services/ai_writing_service.dart';

void main() {
  group('AiWritingService.parseList', () {
    test('标准 JSON 数组', () {
      final out = AiWritingService.parseList(
          '["今天去湖边走了走，风很舒服 #周末去哪儿","菜市场新开的面馆，十块钱吃到扶墙","把阳台收拾了一下，生活突然清爽了"]');
      expect(out.length, 3);
      expect(out.first, contains('湖边'));
    });

    test('markdown 围栏包裹的 JSON 数组', () {
      final out = AiWritingService.parseList(
          '好的，这是候选：\n```json\n["第一条候选文案内容足够长","第二条候选文案内容也够长"]\n```');
      expect(out.length, 2);
    });

    test('非 JSON 的行列表（带序号/破折号）', () {
      final out = AiWritingService.parseList(
          '1. 有些眼神，不用说话就赢了。\n2. 红围巾和眼神里的光，是冬日里最温柔的相遇。\n3. 被这组眼神杀到了。');
      expect(out.length, 3);
      expect(out[0], '有些眼神，不用说话就赢了。');
    });

    test('空输入返回空', () {
      expect(AiWritingService.parseList(''), isEmpty);
      expect(AiWritingService.parseList('好的'), isEmpty);
    });
  });

  group('AiCancelToken 停止生成', () {
    test('取消只执行一次，复位后可重新注册', () {
      final token = AiCancelToken();
      var calls = 0;
      token.registerCancel(() => calls++);
      token.cancel();
      token.cancel();
      expect(token.isCancelled, isTrue);
      expect(calls, 1);

      token.reset();
      token.registerCancel(() => calls++);
      token.cancel();
      expect(calls, 2);
    });

    test('取消发生在注册之前时立即执行中断', () {
      final token = AiCancelToken();
      token.cancel();
      var stopped = false;
      token.registerCancel(() => stopped = true);
      expect(stopped, isTrue);
    });
  });

  group('AiConfig 客户端自配置', () {
    setUp(() => AiConfig.clear());
    tearDown(() => AiConfig.clear());

    test('远程服务必须填 Key，本机模型可留空', () {
      expect(
        const AiConfig(baseUrl: 'https://api.openai.com/v1', model: 'gpt-4o-mini')
            .validate(),
        contains('API Key'),
      );
      expect(
        const AiConfig(
                baseUrl: 'http://127.0.0.1:11434/v1', model: 'qwen2.5:7b')
            .validate(),
        isNull,
      );
      expect(
        const AiConfig(
                baseUrl: 'https://api.example.com/v1', apiKey: 'k', model: 'm')
            .validate(),
        isNull,
      );
    });

    test('公网 http 被拒绝，避免密钥明文传输', () {
      expect(
        const AiConfig(
                baseUrl: 'http://api.example.com/v1',
                apiKey: 'k',
                model: 'm')
            .validate(),
        contains('https'),
      );
    });

    test('保存后能读回，清除后回到未配置', () {
      const cfg = AiConfig(
        enabled: true,
        baseUrl: 'https://api.deepseek.com/v1/',
        apiKey: 'sk-test',
        model: 'deepseek-chat',
      );
      cfg.save();
      final loaded = AiConfig.load();
      expect(loaded.configured, isTrue);
      expect(loaded.normalizedBaseUrl, 'https://api.deepseek.com/v1');
      expect(loaded.apiKey, 'sk-test');
      AiConfig.clear();
      expect(AiConfig.load().configured, isFalse);
    });
  });

  group('AiWritingService.friendlyError', () {
    test('未配置时指向设置页，不再让用户找平台云服务', () {
      final msg = AiWritingService.friendlyError(
          StateError('Bad state: 尚未配置 AI 模型：请到 设置 → AI 能力 配置自己的模型'));
      expect(msg, contains('设置 → AI 能力'));
      expect(msg, isNot(contains('WorkBuddy')));
    });

    test('密钥错误定位到配置页', () {
      final msg = AiWritingService.friendlyError(
          StateError('Bad state: HTTP 401: Invalid API key'));
      expect(msg, contains('API Key 不正确'));
    });
  });
}
