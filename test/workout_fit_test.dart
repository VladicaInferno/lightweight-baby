// The exercise page shows every block without scrolling on any screen size.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lightweight_baby/models.dart';
import 'package:lightweight_baby/screens/workout.dart';
import 'package:lightweight_baby/seed.dart';
import 'package:lightweight_baby/store.dart';
import 'package:lightweight_baby/theme.dart';
import 'package:lightweight_baby/zoom_to_fit.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
  // real letter widths: the default test font is much wider
  setUpAll(() async {
    const mf = '/opt/flutter/bin/cache/artifacts/material_fonts';
    for (final (family, path) in const [
      ('Roboto', '$mf/Roboto-Regular.ttf'),
      ('BebasNeue', 'assets/fonts/BebasNeue-Regular.ttf'),
      ('Oswald', 'assets/fonts/Oswald.ttf'),
    ]) {
      final bytes = ByteData.sublistView(File(path).readAsBytesSync());
      await (FontLoader(family)..addFont(Future.value(bytes))).load();
    }
  });

  // width, height, text scale
  const screens = [
    (320.0, 568.0, 1.0),
    (360.0, 640.0, 1.0),
    (360.0, 640.0, 1.3),
    (360.0, 800.0, 1.0),
    (412.0, 915.0, 1.0),
    (448.0, 997.0, 1.0), // Pixel 9 Pro XL
    (448.0, 997.0, 1.5),
    (800.0, 1280.0, 1.0),
  ];

  for (final (w, h, scale) in screens) {
    testWidgets('fits ${w.round()}×${h.round()}, text ×$scale', (tester) async {
      final st = AppStore.instance..resetForTest();
      await tester.runAsync(() async {
        await st.load(
          dir: await Directory.systemTemp.createTemp('lwb'),
          libraryJson: File('assets/exercises.json').readAsStringSync(),
        );
        st.plans = [buildSeedPlan(withWeights: true)];
        st.settings.seenHints = ['workout'];
        final p = st.activePlan!;
        // last time 12 reps: the LIGHTWEIGHT! block, the tallest variant
        final old = st.startSession(p, 0);
        for (final it in p.days[0].items) {
          final time = st.exercise(it.exerciseId).kind == ExKind.time;
          st.recordEntry(
            old,
            SetEntry(
              id: newId('set'),
              exerciseId: it.exerciseId,
              weight: time ? null : it.weight,
              reps: time ? null : 12,
              seconds: time ? 60 : null,
              time: old.start,
            ),
          );
        }
        st.finishActive(durationMin: 60, calories: 400);
        st.startSession(p, 0);
      });
      final s = st.active!;

      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = Size(w * 2, h * 2);
      tester.view.padding = const FakeViewPadding(top: 80, bottom: 48);
      addTearDown(tester.view.reset);

      for (var i = 0; i < s.exerciseOrder.length; i++) {
        s.currentIndex = i;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: WorkoutScreen(key: UniqueKey()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull, reason: 'exercise $i');
        final fit = find.byType(ZoomToFit);
        // nothing inside scrolls up or down
        expect(
          find.byWidgetPredicate(
            (x) => x is Scrollable && x.axisDirection == AxisDirection.down,
          ),
          findsNothing,
        );
        final r = tester.renderObject<RenderZoomToFit>(fit);
        if (i == 1) debugPrint('$w×$h ×$scale: zoom ${r.zoom}');
        expect(r.child!.size.height * r.zoom, closeTo(r.size.height, 0.01));
        expect(
          tester.getBottomLeft(fit).dy,
          lessThanOrEqualTo(
            tester
                .getTopLeft(
                  find.text('DONE · NEXT').evaluate().isEmpty
                      ? find.text('DONE · FINISH')
                      : find.text('DONE · NEXT'),
                )
                .dy,
          ),
        );
      }

      // taps land on the zoomed buttons
      s.currentIndex = 1;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(theme: buildTheme(), home: const WorkoutScreen()),
      );
      await tester.tap(find.byIcon(Icons.keyboard_arrow_up_rounded));
      await tester.pump();
      expect(find.text('13'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 25)); // autosave timers
    });
  }
}
