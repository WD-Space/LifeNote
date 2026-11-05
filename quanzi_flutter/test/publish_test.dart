// 发布页冒烟测试：类型只有「生活 / 网站」两种，网站类型也要有「介绍图片 / 视频」入口。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/screens/publish.dart';

void main() {
  testWidgets('类型只有生活与网站，网站可上传介绍图片 / 视频', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Publish()));
    await tester.pumpAndSettle();

    // 图文 / 视频已合并为「生活」
    expect(find.text('生活'), findsOneWidget);
    expect(find.text('网站'), findsOneWidget);
    expect(find.text('图文'), findsNothing);
    expect(find.text('视频'), findsNothing);

    // 默认生活：媒体区有「添加图片 / 视频」入口（标题与空态按钮各一处）
    expect(find.text('添加图片 / 视频'), findsWidgets);

    // 切到网站类型
    await tester.tap(find.text('网站'));
    await tester.pumpAndSettle();

    expect(find.text('介绍图片 / 视频'), findsOneWidget);
    expect(find.text('用截图或演示视频说明这个网站，第一张图片会成为封面'), findsOneWidget);
    expect(find.textContaining('https:// 你的网站地址'), findsOneWidget);
  });

  testWidgets('从「网站」入口进入时预选网站类型', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Publish(initialKind: 'app')));
    await tester.pumpAndSettle();

    // 预选成功后应直接出现地址输入与介绍媒体区
    expect(find.textContaining('https:// 你的网站地址'), findsOneWidget);
    expect(find.text('介绍图片 / 视频'), findsOneWidget);
  });
}
