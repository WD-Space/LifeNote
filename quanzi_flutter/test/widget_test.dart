// 基础冒烟测试：验证应用能启动并渲染游客首页。
// 当前产品策略：未登录直接进入首页，登录页按需压栈。
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/main.dart';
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
}
