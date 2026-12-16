// 基础冒烟测试：验证应用能启动并渲染游客首页。
// 当前产品策略：未登录直接进入首页，登录页按需压栈。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/main.dart';
import 'package:quanzi_flutter/app_shell.dart';
import 'package:quanzi_flutter/app_state.dart';

void main() {
  testWidgets('app boots and renders guest home',
      (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const QuanziApp());
    await tester.pumpAndSettle();
    expect(find.text('搜索笔记、用户、话题'), findsOneWidget);
    expect(find.text('登录'), findsWidgets);
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('desktop sidebar toggles from top bar', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      HomeShell.sidebarVisible.value = true;
    });
    appState.init();
    HomeShell.sidebarVisible.value = true;

    await tester.pumpWidget(const QuanziApp());
    await tester.pumpAndSettle();

    expect(find.byTooltip('收起侧栏'), findsOneWidget);
    await tester.tap(find.byTooltip('收起侧栏'));
    await tester.pumpAndSettle();

    expect(HomeShell.sidebarVisible.value, isFalse);
    expect(find.byTooltip('展开侧栏'), findsOneWidget);
  });
}
