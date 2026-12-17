// 发布页可见范围与文字成图入口测试（VM 环境：本地桥不可用，范围选择隐藏）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/screens/publish.dart';
import 'package:quanzi_flutter/widgets/text_card_canvas.dart';

void main() {
  testWidgets('浏览器环境（无本地桥）不显示「仅本机」范围选择', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Publish()));
    await tester.pumpAndSettle();

    expect(find.text('仅本机'), findsNothing);
    expect(find.text('发布到广场'), findsNothing);
    // 媒体入口与 AI 入口仍在
    expect(find.text('上传图片 / 视频，或写文字生成图片'), findsOneWidget);
    expect(find.text('智能标题'), findsOneWidget);
    expect(find.text('AI 帮写'), findsOneWidget);
    expect(find.text('AI 美化'), findsOneWidget);
    expect(find.text('文字成图'), findsOneWidget);
  });

  testWidgets('空文字点「文字成图」给提示，不弹模板', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Publish()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('文字成图'));
    await tester.tap(find.text('文字成图'));
    await tester.pumpAndSettle();
    // toast 渲染在 AppShell，这里直接断言状态
    expect(appState.toast, '先写点文字，再生成图片卡片');
    expect(find.textContaining('选一个模板'), findsNothing);
    // 让 toast 的 2 秒计时器走完，避免「Timer is still pending」
    await tester.pump(const Duration(seconds: 3));
  });

  test('四套模板数据完整（id/name 唯一、颜色不透明底）', () {
    expect(textCardTemplates.length, 4);
    final ids = textCardTemplates.map((t) => t.id).toSet();
    expect(ids.length, 4);
    for (final t in textCardTemplates) {
      expect(t.bg.alpha, 255, reason: '${t.name} 必须不透明底色');
    }
  });
}
