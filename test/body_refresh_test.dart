// Regression: logging a weigh-in must update the Body tab right away.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lightweight_baby/main.dart';
import 'package:lightweight_baby/store.dart';
import 'package:lightweight_baby/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
  testWidgets('Body tab refreshes after logging weight', (tester) async {
    final st = AppStore.instance..resetForTest();
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('lwb');
      await st.load(
        dir: dir,
        libraryJson: File('assets/exercises.json').readAsStringSync(),
      );
    });
    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(), home: const HomeShell()),
    );
    await tester.tap(find.text('Body'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Log today'), findsOneWidget);

    await tester.tap(find.text('Log today'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.enterText(find.byType(TextField), '83.4');
    await tester.tap(find.text('Save'));
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 200)),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(st.todayWeight?.kg, 83.4);
    expect(find.text('Log today'), findsNothing);
    expect(find.text('Log weight'), findsOneWidget);
  });
}
