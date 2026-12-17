// 无账号体系：设置页不再出现账号与安全、退出登录等入口。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/screens/settings.dart';

void main() {
  testWidgets('设置页只有本机空间与家庭空间相关项', (tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: Settings()));
    await tester.pumpAndSettle();

    expect(find.text('账号与安全'), findsNothing);
    expect(find.text('退出登录'), findsNothing);
    expect(find.text('消息通知'), findsNothing);
    expect(find.text('连接家庭空间'), findsOneWidget);
    expect(find.text('AI 能力'), findsOneWidget);
  });
}
