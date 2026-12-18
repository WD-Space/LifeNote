// 家庭空间连接页：非 Mac 端展示连接入口与主机开启指引，并校验空输入提示。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lifenote/app_state.dart';
import 'package:lifenote/screens/lan_connect.dart';
import 'package:lifenote/widgets/lan_host_panel.dart';

void main() {
  testWidgets('手机端连接页展示主机开启指引与记住令牌选项', (tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: LanConnectScreen()));
    await tester.pumpAndSettle();

    expect(find.text('连接 Mac 家庭主机'), findsOneWidget);
    expect(find.text('怎么让另一台 Mac 当主机？'), findsOneWidget);
    expect(find.text('在这台设备记住访问令牌'), findsOneWidget);
    expect(find.text('本机作为家庭主机'), findsNothing);
  });

  testWidgets('空地址点连接会给出明确提示', (tester) async {
    appState.init();
    await tester.pumpWidget(const MaterialApp(home: LanConnectScreen()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('连接并读取内容'));
    await tester.tap(find.text('连接并读取内容'));
    await tester.pumpAndSettle();

    expect(find.text('请输入主机地址，或粘贴主机给出的连接串'), findsOneWidget);
  });

  testWidgets('非 Mac 环境的主机面板提示不能作为主机', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LanHostPanel())),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining('当前设备不能作为家庭主机'),
      findsOneWidget,
    );
  });
}
