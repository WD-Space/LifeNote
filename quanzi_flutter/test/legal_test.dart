import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/screens/legal.dart';

void main() {
  testWidgets('用户协议页可渲染并展示条款', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LegalScreen('terms')));
    expect(find.text('用户协议'), findsWidgets);
    expect(find.text('一、服务说明'), findsOneWidget);
    expect(find.text('五、免责与变更'), findsOneWidget);
  });

  testWidgets('隐私政策页可渲染并展示条款', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LegalScreen('privacy')));
    expect(find.text('隐私政策'), findsWidgets);
    expect(find.text('一、我们收集的信息'), findsOneWidget);
    expect(find.text('五、你的权利'), findsOneWidget);
  });
}
