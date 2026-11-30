// AI 文案服务测试：模型输出解析的容错（JSON 数组 / 围栏 / 行列表）。
import 'package:flutter_test/flutter_test.dart';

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
}
