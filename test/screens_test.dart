// Renders the main screens to PNG files (test/goldens) for visual review.
// Run: flutter test test/screens_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lightweight_baby/food/meal.dart';
import 'package:lightweight_baby/food/my_food.dart';
import 'package:lightweight_baby/health/health_data.dart';
import 'package:lightweight_baby/main.dart';
import 'package:lightweight_baby/media/now_playing.dart';
import 'package:lightweight_baby/models.dart';
import 'package:lightweight_baby/seed.dart';
import 'package:lightweight_baby/screens/finish.dart';
import 'package:lightweight_baby/screens/food.dart';
import 'package:lightweight_baby/screens/food_setup.dart';
import 'package:lightweight_baby/screens/meal_edit.dart';
import 'package:lightweight_baby/screens/home.dart';
import 'package:lightweight_baby/screens/my_foods.dart';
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
  setUpAll(() => initializeDateFormatting());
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
    await _font('Oswald', ['assets/fonts/Oswald.ttf']);
  });

  Future<void> seedData() async {
    final st = AppStore.instance..resetForTest();
    final dir = await Directory.systemTemp.createTemp('lwb');
    await st.load(
      dir: dir,
      libraryJson: File('assets/exercises.json').readAsStringSync(),
    );
    st.plans = [buildSeedPlan(withWeights: true)];
    // tips are covered by guide_shots_test; keep these screens clean
    st.settings.seenHints = [
      for (final h in ['train', 'workout', 'progress', 'food', 'body', 'plans'])
        h,
    ];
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
      st.healthDays[dateKey(day)] = HealthDay(
        date: day,
        v: {'steps': 6240.0 + d * 311, 'resting_hr': 57.0 + d % 3},
        sources: 'Mi Fitness',
      );
      final wake = day.add(const Duration(hours: 7, minutes: 20));
      st.sleeps['sleep_$d'] = SleepNight(
        id: 'sleep_$d',
        start: wake.subtract(const Duration(hours: 7, minutes: 45)),
        end: wake,
        deepMin: 80,
        lightMin: 250,
        remMin: 95,
        awakeMin: 20,
        source: 'com.mi.health',
      );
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
    // last time 12 reps on the bench: the "Lightweight!" prompt shows
    final benchLast = st.lastResult('bench_press', excludeId: st.active!.id)!;
    final keepReps = benchLast.$1.reps;
    benchLast.$1.reps = 12;
    await shot(tester, WorkoutScreen(key: UniqueKey()), '08b_lightweight');
    // +5 in the red block raises the working weight; the block turns normal
    expect(find.text('LIGHTWEIGHT!'), findsOneWidget);
    await tester.tap(find.text('+5'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('80'), findsWidgets);
    expect(find.text('LIGHTWEIGHT!'), findsNothing);
    benchLast.$1.reps = keepReps;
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
    st.discardActive();
    await shot(tester, const FoodScreen(), '14_food');
    await shot(
      tester,
      MealEditScreen(meal: st.meals.last, isNew: false),
      '15_meal',
    );
    await shot(tester, const NutritionProfileScreen(), '16_profile');
    // Ukrainian
    st.settings.language = 'uk';
    await shot(tester, const HomeShell(), '17_uk_home');
    await shot(tester, const FoodScreen(), '18_uk_food');
    st.startSession(st.activePlan!, 0);
    st.active!.currentIndex = 1;
    await shot(tester, WorkoutScreen(key: UniqueKey()), '19_uk_workout');
    st.discardActive();
    await shot(
      tester,
      const HomeShell(),
      '20_uk_settings',
      act: () async {
        await tester.tap(find.text('Опції'));
      },
    );
    await shot(
      tester,
      const HomeShell(),
      '21_uk_progress',
      act: () async {
        await tester.tap(find.text('Прогрес'));
      },
    );
    await shot(
      tester,
      const HomeShell(),
      '22_uk_body',
      act: () async {
        await tester.tap(find.text('Тіло'));
      },
    );
    st.settings.language = 'en';
    final jpeg = File('assets/ex/Ab_Roller_0.jpg').readAsBytesSync();
    await shot(
      tester,
      MealEditScreen(
        meal: Meal(
          id: 'meal_new',
          time: DateTime.now(),
          type: MealType.lunch,
          source: 'photo',
        ),
        isNew: true,
        newPhoto: jpeg,
      ),
      '23_meal_new_photo',
    );

    // v1.7: music bar on the workout screen
    final np = NowPlaying.instance..debugSupported = true;
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('lwb/media'),
      (c) async {
        calls.add(c.method);
        return c.method == 'state'
            ? {
                'access': true,
                'title': 'Eye of the Tiger',
                'artist': 'Survivor',
                'playing': true,
                'app': 'com.google.android.apps.youtube.music',
                'artKey': 'a',
                'art': File('assets/logo_mark.png').readAsBytesSync(),
              }
            : null;
      },
    );
    st.startSession(st.activePlan!, 0);
    st.active!.currentIndex = 1;
    await shot(tester, WorkoutScreen(key: UniqueKey()), '24_workout_music');
    expect(find.text('Eye of the Tiger'), findsOneWidget);
    await tester.tap(find.byTooltip('Pause'));
    await tester.tap(find.byTooltip('Next'));
    await tester.pump(const Duration(seconds: 1));
    expect(calls, containsAll(['pause', 'next']));
    st.discardActive();
    // the bar stops asking once the workout is closed
    await tester.pumpWidget(const SizedBox());
    calls.clear();
    await tester.pump(const Duration(seconds: 3));
    expect(calls, isEmpty);
    np.debugSupported = null;

    // calories from the watch and the app's own estimate
    final ses = st.sessions.last
      ..watchId = 'w'
      ..watchSource = 'com.xiaomi.wearable'
      ..kcalSrc = KcalSrc.hr;
    await shot(
      tester,
      SessionDetailScreen(sessionId: ses.id),
      '25_session_estimate',
    );
    expect(find.text('From Mi Fitness'), findsOneWidget);
    expect(find.text('≈${ses.calories}'), findsOneWidget);

    st.upsertMyFood(
      MyFood(
        id: 'f1',
        name: 'Whey protein, chocolate',
        nickname: 'Protein',
        serving: '1 scoop',
        servingG: 39,
        kcal: 140,
        protein: 30,
        fat: 1,
        carbs: 2,
      ),
    );
    await shot(tester, const MyFoodsScreen(), '26_my_products');
    await shot(tester, MyFoodEditScreen(food: st.myFoods.single), '27_product');
    await shot(
      tester,
      MealEditScreen(
        meal: Meal(
          id: 'meal_text',
          time: DateTime.now(),
          type: MealType.snack,
          source: 'text',
        ),
        isNew: true,
      ),
      '28_meal_products',
      act: () async => tester.tap(find.text('Protein')),
    );
    expect(find.text('Protein ×1'), findsOneWidget);
  });
}
