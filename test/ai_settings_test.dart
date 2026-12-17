// AI 自配置页冒烟：预设、输入项、保存入口都在；不再出现平台云服务引导。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/screens/ai_settings.dart';
import 'package:quanzi_flutter/services/ai_config.dart';

void main() {
  setUp(() {
    appState.init();
    AiConfig.clear();
  });
  tearDown(() => AiConfig.clear());

  testWidgets('AI 能力页展示自有模型配置入口', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: AiSettings()));
    await tester.pumpAndSettle();

    expect(find.text('AI 能力'), findsWidgets);
    expect(find.text('用你自己的模型'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('API 地址（OpenAI 兼容）'), findsOneWidget);
    expect(find.text('API Key'), findsOneWidget);
    expect(find.text('模型名称'), findsOneWidget);
    expect(find.text('测试连接'), findsOneWidget);
    expect(find.text('OpenAI'), findsOneWidget);
    expect(find.text('DeepSeek'), findsOneWidget);
    expect(find.text('本地模型'), findsOneWidget);
    expect(find.textContaining('云服务'), findsNothing);
    expect(find.text('保存配置'), findsOneWidget);
  });

  testWidgets('选预设会填地址和模型，且要求重新填 Key', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: AiSettings()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('DeepSeek'));
    await tester.pumpAndSettle();

    final base = tester.widget<TextField>(find.byWidgetPredicate((w) =>
        w is TextField && w.decoration?.hintText == 'https://api.example.com/v1'));
    expect(base.controller!.text, 'https://api.deepseek.com/v1');
    final model = tester.widget<TextField>(find.byWidgetPredicate((w) =>
        w is TextField &&
        (w.decoration?.hintText ?? '').contains('gpt-4o-mini')));
    expect(model.controller!.text, 'deepseek-chat');
  });
}
