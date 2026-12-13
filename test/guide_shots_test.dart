// Screenshots for the PDF user guide, in English and Ukrainian.
// Run: GUIDE_SHOTS=1 flutter test test/guide_shots_test.dart --update-goldens
// Output: test/guide/<lang>/*.png (git-ignored).
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lightweight_baby/food/meal.dart';
import 'package:lightweight_baby/main.dart';
import 'package:lightweight_baby/onboarding/hints.dart';
import 'package:lightweight_baby/onboarding/welcome.dart';
import 'package:lightweight_baby/screens/settings.dart';
import 'package:lightweight_baby/screens/body_weight.dart';
import 'package:lightweight_baby/models.dart';
import 'package:lightweight_baby/seed.dart';
import 'package:lightweight_baby/screens/finish.dart';
import 'package:lightweight_baby/screens/food.dart';
import 'package:lightweight_baby/screens/food_setup.dart';
import 'package:lightweight_baby/screens/meal_edit.dart';
import 'package:lightweight_baby/screens/plans.dart';
import 'package:lightweight_baby/screens/progress.dart';
import 'package:lightweight_baby/screens/exercise_detail.dart';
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
  setUpAll(() => initializeDateFormatting());
  const mf = '/opt/flutter/bin/cache/artifacts/material_fonts';
  final enabled = Platform.environment.containsKey('GUIDE_SHOTS');
  setUpAll(() async {
    if (!enabled) return;
    await _font('Roboto', [
      '$mf/Roboto-Regular.ttf',
      '$mf/Roboto-Medium.ttf',
      '$mf/Roboto-Bold.ttf',
      '$mf/Roboto-Black.ttf',
    ]);
    await _font('MaterialIcons', ['$mf/MaterialIcons-Regular.otf']);
    await _font('BebasNeue', ['assets/fonts/BebasNeue-Regular.ttf']);
    await _font('Oswald', ['assets/fonts/Oswald.ttf']);
    // arrows and other symbols Roboto lacks (the phone has system fallbacks)
    await _font('DejaVu', [
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
    ]);
  });

  Future<void> seedData() async {
    final st = AppStore.instance..resetForTest();
    final dir = await Directory.systemTemp.createTemp('lwb');
    await st.load(
      dir: dir,
      libraryJson: File('assets/exercises.json').readAsStringSync(),
    );
    st.plans = [buildSeedPlan(withWeights: true)];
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
    // food log
    st.settings
      ..sex = 'male'
      ..birthYear = 1995
      ..heightCm = 182
      ..goal = 'cut'
      ..goalRateG = 400
      ..healthConnect = true;
    final today = dateOnly(now);
    const menu = [
      ('Oatmeal with banana and whey', 540.0, 38.0, 12.0, 72.0, 8),
      ('Buckwheat with chicken breast', 690.0, 58.0, 14.0, 78.0, 13),
      ('Greek yogurt with berries', 210.0, 18.0, 5.0, 24.0, 16),
      ('Salmon, rice and salad', 760.0, 44.0, 28.0, 80.0, 20),
    ];
    for (var d = 8; d >= 0; d--) {
      final day = today.subtract(Duration(days: d));
      st.dayEnergy[dateKey(day)] = DayEnergy(
        date: day,
        activeKcal: d == 0 ? 410 : 520 + (d * 37) % 260,
        steps: d == 0 ? 6240 : 7000 + (d * 911) % 5000,
      );
      for (final (i, (name, k, p, f, c, h)) in menu.indexed) {
        if (d == 0 && i == 3) continue;
        final t = day.add(Duration(hours: h, minutes: 10 + i * 7));
        st.meals.add(
          Meal(
            id: 'meal_${d}_$i',
            time: t,
            type: mealTypeFor(t),
            name: name,
            kcal: k + (d % 3) * 40,
            protein: p,
            fat: f,
            carbs: c,
            source: i == 2 ? 'text' : 'photo',
            model: 'claude-haiku-5-5',
            confidence: 'medium',
            aiNote: 'Cooking oil is not visible; assumed 1 tsp.',
            items: [
              FoodItem(name: name.split(' ').first, grams: 200, kcal: k * 0.6),
              FoodItem(name: 'Other', grams: 120, kcal: k * 0.4),
            ],
          ),
        );
      }
    }
    st.meals.sort((a, b) => a.time.compareTo(b.time));
  }

  // Button and chip styles have no font family (the phone uses Roboto by
  // default); tests have no default font, so set it explicitly.
  ThemeData theme() {
    final t = buildTheme();
    const r = 'Roboto';
    WidgetStatePropertyAll<TextStyle?> ts(double size, FontWeight w) =>
        WidgetStatePropertyAll(
          TextStyle(
            fontFamily: r,
            fontFamilyFallback: const ['DejaVu'],
            fontSize: size,
            fontWeight: w,
          ),
        );
    return t.copyWith(
      textTheme: _fallback(t.textTheme.apply(fontFamily: r)),
      filledButtonTheme: FilledButtonThemeData(
        style: t.filledButtonTheme.style!.copyWith(
          textStyle: ts(16, FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: t.outlinedButtonTheme.style!.copyWith(
          textStyle: ts(15, FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: t.textButtonTheme.style!.copyWith(
          textStyle: ts(14, FontWeight.w600),
        ),
      ),
      chipTheme: t.chipTheme.copyWith(
        labelStyle: const TextStyle(
          fontFamily: r,
          fontFamilyFallback: ['DejaVu'],
          fontSize: 14,
        ),
      ),
    );
  }

  late String lang;

  Future<void> shot(
    WidgetTester tester,
    Widget w,
    String name, {
    Future<void> Function()? act,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: theme(),
        home: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'Roboto',
            fontFamilyFallback: ['DejaVu'],
          ),
          child: w,
        ),
      ),
    );
    Future<void> cache() => tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await cache();
    await tester.pump(const Duration(milliseconds: 600));
    if (act != null) await act();
    await tester.pump(const Duration(seconds: 2));
    await cache();
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('guide/$lang/$name.png'),
    );
  }

  Future<void> pageTo(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.tap(find.byType(FilledButton).last);
      for (var f = 0; f < 30; f++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
  }

  for (final l in ['en', 'uk']) {
    testWidgets('guide $l', skip: !enabled, (tester) async {
      lang = l;
      await tester.runAsync(seedData);
      final st = AppStore.instance;
      st.settings.language = l;
      st.settings.onboarded = false;
      st.settings.reminderOn = true;
      st.settings.reminderHour = 9;
      st.settings.reminderMinute = 30;
      void allTips(bool seen) => st.settings.seenHints = seen
          ? [
              Hints.train,
              Hints.workout,
              Hints.progress,
              Hints.food,
              Hints.body,
              Hints.plans,
              Hints.settings,
            ]
          : [];
      // welcome flow
      Widget welcome() => WelcomeFlow(onDone: () {});
      await shot(tester, welcome(), '01_welcome');
      await shot(tester, welcome(), '02_how', act: () => pageTo(tester, 1));
      await shot(tester, welcome(), '03_start', act: () => pageTo(tester, 2));
      await shot(tester, welcome(), '04_extras', act: () => pageTo(tester, 3));
      st.settings.onboarded = true;
      // tabs with tips
      allTips(false);
      await shot(tester, const HomeShell(), '05_home_tip');
      allTips(true);
      await shot(tester, const HomeShell(), '06_home');
      await shot(tester, const PlansScreen(), '07_plans');
      await shot(
        tester,
        PlanEditScreen(plan: st.activePlan!.deepCopy()),
        '08_plan_edit',
      );
      await shot(
        tester,
        ExerciseDetailScreen(exerciseId: 'bench_press'),
        '09_exercise',
      );
      // workout
      st.settings.seenHints = [];
      st.startSession(st.activePlan!, 0);
      st.active!.currentIndex = 1;
      await shot(tester, WorkoutScreen(key: UniqueKey()), '10_workout_tip');
      allTips(true);
      await shot(tester, WorkoutScreen(key: UniqueKey()), '11_workout');
      st.active!.currentIndex = 11;
      await shot(tester, WorkoutScreen(key: UniqueKey()), '12_workout_plank');
      await shot(tester, const FinishScreen(), '13_finish');
      st.discardActive();
      await shot(tester, const ProgressScreen(), '14_progress');
      await shot(
        tester,
        const ProgressScreen(),
        '15_workouts',
        act: () async {
          await tester.tap(
            find.text(l == 'uk' ? 'Тренування' : 'Workouts').first,
          );
        },
      );
      await shot(tester, const FoodScreen(), '16_food');
      await shot(
        tester,
        MealEditScreen(meal: st.meals.last, isNew: false),
        '17_meal',
      );
      await shot(tester, const NutritionProfileScreen(), '18_profile');
      await shot(tester, const BodyWeightScreen(), '19_body');
      await shot(tester, const SettingsScreen(), '20_settings');
      await shot(
        tester,
        const SettingsScreen(),
        '21_settings_more',
        act: () async {
          await tester.drag(
            find.byType(ListView).first,
            const Offset(0, -1400),
          );
        },
      );
      await shot(
        tester,
        const SettingsScreen(),
        '22_settings_end',
        act: () async {
          await tester.drag(
            find.byType(ListView).first,
            const Offset(0, -6000),
          );
        },
      );
      st.settings.language = 'en';
    });
  }
}

TextTheme _fallback(TextTheme t) {
  TextStyle? f(TextStyle? s) =>
      s?.copyWith(fontFamilyFallback: [...?s.fontFamilyFallback, 'DejaVu']);
  return t.copyWith(
    displayLarge: f(t.displayLarge),
    displayMedium: f(t.displayMedium),
    displaySmall: f(t.displaySmall),
    headlineLarge: f(t.headlineLarge),
    headlineMedium: f(t.headlineMedium),
    headlineSmall: f(t.headlineSmall),
    titleLarge: f(t.titleLarge),
    titleMedium: f(t.titleMedium),
    titleSmall: f(t.titleSmall),
    bodyLarge: f(t.bodyLarge),
    bodyMedium: f(t.bodyMedium),
    bodySmall: f(t.bodySmall),
    labelLarge: f(t.labelLarge),
    labelMedium: f(t.labelMedium),
    labelSmall: f(t.labelSmall),
  );
}
