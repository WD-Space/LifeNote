import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quanzi_flutter/models.dart';
import 'package:quanzi_flutter/screens/app_view.dart';

void main() {
  testWidgets('app view address lives in top-right menu instead of bottom snackbar',
      (tester) async {
    final note = Note.fromJson({
      'id': 'app-test',
      'author_id': 'u',
      'title': 'AI杀',
      'kind': 'app',
      'url': 'https://aisha-game.app.workbuddy.host/?sharecode=TEST123',
      'status': 'approved',
    });

    await tester.pumpWidget(MaterialApp(home: AppView(note)));
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();

    expect(find.text('页面地址'), findsOneWidget);
    expect(find.text('复制页面地址'), findsOneWidget);
    expect(find.textContaining('sharecode=TEST123'), findsWidgets);
    expect(find.byType(SnackBar), findsNothing);
  });
}
