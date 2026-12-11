// Renders the main screens to PNG files (test/goldens) for visual review.
// Run: flutter test test/screens_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lightweight_baby/main.dart';
import 'package:lightweight_baby/models.dart';
import 'package:lightweight_baby/screens/finish.dart';
import 'package:lightweight_baby/screens/home.dart';
import 'package:lightweight_baby/screens/plans.dart';
import 'package:lightweight_baby/screens/progress.dart';
import 'package:lightweight_baby/screens/exercise_detail.dart';
import 'package:lightweight_baby/screens/splash.dart';
import 'package:lightweight_baby/screens/workout.dart';
import 'package:lightweight_baby/store.dart';
import 'package:lightweight_baby/theme.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _font(String family, List<String> paths) async {
  final l = FontLoader(family);
  for (final p in paths) {
    l.addFont(
      Future.value(
        ByteData.sublistView(Uint8List.fromList(File(p).readAsBytesSync())),
      ),
    );
  }
  await l.load();
}

void main() {
  const mf = '/opt/flutter/bin/cache/artifacts/material_fonts';
  setUpAll(() async {
    await _font('Roboto', [
      '$mf/Roboto-Regular.ttf',
      '$mf/Roboto-Medium.ttf',
      '$mf/Roboto-Bold.ttf',
      '$mf/Roboto-Black.ttf',
    ]);
    await _font('MaterialIcons', ['$mf/MaterialIcons-Regular.otf']);
    await _font('BebasNeue', ['assets/fonts/BebasNeue-Regular.ttf']);
  });

  Future<void> seedData() async {
    final st = AppStore.instance..resetForTest();
    final dir = await Directory.systemTemp.createTemp('lwb');
    await st.load(
      dir: dir,
      libraryJson: File('assets/exercises.json').readAsStringSync(),
    );
    final p = st.activePlan!;
    final now = DateTime.now();
    // 9 past workouts with slow progression
    for (var w = 0; w < 9; w++) {
      final di = w % 3;
      final s = st.startSession(p, di);
      s.start = now.subtract(Duration(days: 27 - w * 3));
      for (final it in p.days[di].items) {
        final ex = st.exercise(it.exerciseId);
        st.recordEntry(
          s,
          SetEntry(
            id: newId('set'),
            exerciseId: it.exerciseId,
            weight: ex.kind == ExKind.time
                ? null
                : (it.weight ?? 0) + (w ~/ 3) * 2.5,
            reps: ex.kind == ExKind.time ? null : (it.reps ?? 10) - (w % 2),
            seconds: ex.kind == ExKind.time ? 60 + w * 5 : null,
            time: s.start,
          ),
        );
      }
      st.finishActive(durationMin: 70 + w, calories: 480 + w * 7);
      st.sessions.last.start = now.subtract(Duration(days: 27 - w * 3));
    }
    for (var d = 60; d >= 0; d--) {
      if (d % 5 == 3) continue;
      final kg = 86.0 - (60 - d) * 0.03 + ((d * 7) % 5 - 2) * 0.25;
      st.setBodyWeight(now.subtract(Duration(days: d)), (kg * 10).round() / 10);
    }
  }

  Future<void> shot(
    WidgetTester tester,
    Widget w,
    String name, {
    Future<void> Function()? act,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400); // ~Pixel 9 Pro XL aspect
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme().copyWith(
          textTheme: buildTheme().textTheme.apply(fontFamily: 'Roboto'),
        ),
        home: DefaultTextStyle(
          style: const TextStyle(fontFamily: 'Roboto'),
          child: w,
        ),
      ),
    );
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        final img = e.widget as Image;
        await precacheImage(img.image, e);
      }
    });
    await tester.pump(const Duration(milliseconds: 600));
    if (act != null) await act();
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('screens', (tester) async {
    await tester.runAsync(seedData);
    final st = AppStore.instance;
    await shot(tester, const SplashScreen(), '00_splash');
    await shot(tester, const HomeShell(), '01_home');
    await shot(
      tester,
      const HomeShell(),
      '02_progress',
      act: () async {
        await tester.tap(find.text('Progress'));
      },
    );
    await shot(
      tester,
      const HomeShell(),
      '03_body',
      act: () async {
        await tester.tap(find.text('Body'));
      },
    );
    await shot(
      tester,
      const HomeShell(),
      '04_settings',
      act: () async {
        await tester.tap(find.text('Settings'));
      },
    );
    await shot(
      tester,
      ExerciseDetailScreen(exerciseId: 'bench_press'),
      '05_exercise',
    );
    await shot(tester, const PlansScreen(), '06_plans');
    await shot(
      tester,
      PlanEditScreen(plan: st.activePlan!.deepCopy()),
      '07_plan_edit',
    );
    // workout
    st.startSession(st.activePlan!, 0);
    st.active!.currentIndex = 1;
    await shot(tester, WorkoutScreen(key: UniqueKey()), '08_workout_bench');
    st.active!.currentIndex = 0;
    await shot(tester, WorkoutScreen(key: UniqueKey()), '09_workout_pullup');
    st.active!.currentIndex = 11;
    await shot(tester, WorkoutScreen(key: UniqueKey()), '10_workout_plank');
    await shot(tester, const FinishScreen(), '11_finish');
    await shot(
      tester,
      const ProgressScreen(),
      '12_workouts',
      act: () async {
        await tester.tap(find.text('Workouts'));
      },
    );
    await shot(tester, const HomeScreen(), '13_home_resume');
  });
}
