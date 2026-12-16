import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ozie/core/debug_log.dart';

void main() {
  setUp(DebugLog.clear);

  testWidgets('debug log widget displays and copies captured logs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DebugBoxOverlay(
          child: Scaffold(body: Center(child: Text('App screen'))),
        ),
      ),
    );

    DebugLog.log('login started', tag: 'AUTH');
    await tester.pump();

    expect(find.text('LOG 1'), findsOneWidget);
    await tester.tap(find.text('LOG 1'));
    await tester.pumpAndSettle();

    expect(find.text('Debug Logs (1/1)'), findsOneWidget);
    expect(find.textContaining('[AUTH] login started'), findsOneWidget);

    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final arguments = call.arguments as Map<dynamic, dynamic>;
          copiedText = arguments['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.tap(find.widgetWithText(TextButton, 'Copy'));
    await tester.pumpAndSettle();

    expect(copiedText, contains('[AUTH] login started'));
  });
}
