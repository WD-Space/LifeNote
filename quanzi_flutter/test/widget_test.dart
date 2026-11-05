// 基础冒烟测试：验证应用能启动并渲染出登录页。
// 演示桩与 Rust 内核一致：初始 step = 'login'，需登录后进入主框架。
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/main.dart';
import 'package:quanzi_flutter/app_state.dart';

void main() {
  testWidgets('app boots and renders login screen',
      (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const QuanziApp());
    await tester.pumpAndSettle();
    // 初始为登录页：应包含 slogan 与验证码登录方式
    expect(find.text('圈子'), findsWidgets);
    expect(find.text('获取验证码'), findsOneWidget);
    expect(find.text('WorkBuddy 账号登录'), findsOneWidget);
  });
}
