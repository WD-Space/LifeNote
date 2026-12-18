// 频道成员展示应显示真实用户，而不是频道名称。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lifenote/app_state.dart';
import 'package:lifenote/models.dart';
import 'package:lifenote/screens/channel.dart';

void main() {
  testWidgets('频道成员显示本机用户和笔记作者，不显示频道名', (tester) async {
    appState.init();
    appState.setDisplayName('小明');
    final channel = Channel(
      authorId: 'u1',
      name: '资源频道',
      avatar: '资',
      grad: '',
      notes: [
        Note.fromJson({
          'id': 'm1',
          'author_id': 'u2',
          'author_name': '制作人',
          'title': '一条笔记',
          'content': '正文',
        }),
      ],
      subscribers: 0,
    );
    await tester.pumpWidget(MaterialApp(home: ChannelProfileScreen(channel)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('成员'));
    await tester.pumpAndSettle();

    expect(find.text('小明'), findsOneWidget);
    expect(find.text('制作人'), findsOneWidget);
    expect(find.text('频道创建者'), findsOneWidget);
    expect(find.text('频道成员'), findsOneWidget);
    // 频道名只应出现在头部一次，不能被当成成员再出现一次。
    expect(find.text('资源频道'), findsOneWidget);
  });
}
