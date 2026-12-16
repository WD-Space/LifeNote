// 账号与安全页冒烟测试：没有云会话时页面能正常渲染，不炸。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/screens/account_security.dart';

void main() {
  testWidgets('账号与安全页可渲染（无身份记录时给出提示）', (WidgetTester tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: AccountSecurity()));
    await tester.pumpAndSettle();

    expect(find.text('账号与安全'), findsOneWidget);
    expect(find.text('已绑定的登录方式'), findsOneWidget);
    expect(find.text('添加新的绑定'), findsOneWidget);
    // 无云会话时不崩，绑定区正常给出入口
    expect(find.textContaining('绑定'), findsWidgets);
  });
}
