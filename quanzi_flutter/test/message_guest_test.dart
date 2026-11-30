import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanzi_flutter/app_state.dart';
import 'package:quanzi_flutter/screens/message.dart';
import 'package:quanzi_flutter/screens/notify.dart';
import 'package:quanzi_flutter/screens/profile.dart';

void main() {
  test('guest init never shows demo unread badge', () {
    // mock 数据里 c1.unread=2，游客 init 必须清零，不能带出假未读。
    appState.init();
    expect(appState.authed, isFalse);
    expect(appState.unread, 0);
  });

  testWidgets('guest message page hides demo conversations', (tester) async {
    appState.init();
    appState.browseAsGuest();
    await tester.pumpWidget(const MaterialApp(home: MessageScreen()));
    await tester.pumpAndSettle();

    expect(find.text('登录后查看消息'), findsOneWidget);
    expect(find.text('林小满'), findsNothing);
    expect(find.text('安大白'), findsNothing);
    expect(appState.unread, 0);
  });

  testWidgets('guest notify page hides demo notifications', (tester) async {
    appState.init();
    appState.browseAsGuest();
    await tester.pumpWidget(const MaterialApp(home: NotifyScreen()));
    await tester.pumpAndSettle();

    expect(find.text('登录后查看通知'), findsOneWidget);
  });

  testWidgets('guest profile page hides fake stats and notes', (tester) async {
    appState.init();
    appState.browseAsGuest();
    await tester.pumpWidget(const MaterialApp(home: ProfileScreen()));
    await tester.pumpAndSettle();

    expect(find.text('未登录'), findsOneWidget);
    expect(find.text('登录后查看你的主页'), findsWidgets);
    expect(find.text('去登录'), findsWidgets);
  });
}
