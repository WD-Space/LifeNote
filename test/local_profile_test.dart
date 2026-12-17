// 无账号体系测试：本机空间不需要登录，内容为空时也能正常渲染。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/screens/profile.dart';

void main() {
  test('本机空间没有未读角标', () {
    appState.init();
    appState.browseAsGuest();
    expect(appState.unread, 0);
  });

  testWidgets('本机个人中心不显示登录引导与假粉丝数据', (tester) async {
    appState.init();
    appState.browseAsGuest();
    await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
    await tester.pumpAndSettle();

    expect(find.text('去登录'), findsNothing);
    expect(find.text('粉丝'), findsNothing);
    expect(find.text('我的频道'), findsOneWidget);
  });
}
