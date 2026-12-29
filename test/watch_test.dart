import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lightweight_baby/cloud/analysis_export.dart';
import 'package:lightweight_baby/csv_io.dart';
import 'package:lightweight_baby/health/watch_match.dart';
import 'package:lightweight_baby/models.dart';
import 'package:lightweight_baby/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final lib = File('assets/exercises.json').readAsStringSync();

  Future<AppStore> fresh() async {
    final dir = await Directory.systemTemp.createTemp('lwb');
    final st = AppStore.instance;
    st.resetForTest();
    await st.load(dir: dir, libraryJson: lib);
    return st;
  }

  // The Mi Fitness "Strength" workout of 10 Dec 2026 (from the screenshot).
  final miFitness = WatchWorkout(
    id: 'hc-1',
    start: DateTime(2026, 12, 10, 20, 9),
    end: DateTime(2026, 12, 10, 21, 28, 16),
    type: 'STRENGTH_TRAINING',
    source: 'com.mi.health',
    activeKcal: 540,
    totalKcal: 711,
    avgHr: 112,
    maxHr: 149,
  );
  final run = WatchWorkout(
    id: 'hc-2',
    start: DateTime(2026, 12, 9, 7),
    end: DateTime(2026, 12, 9, 7, 30),
    type: 'RUNNING',
    source: 'com.mi.health',
    activeKcal: 300,
  );

  Session appWorkout(
    String id,
    DateTime start,
    DateTime end, {
    int? kcal = 400, // typed by hand
  }) => Session(
    id: id,
    planId: 'p',
    dayId: 'd',
    dayName: 'Day A',
    start: start,
    end: end,
    finished: true,
    durationMin: end.difference(start).inMinutes,
    calories: kcal,
    kcalSrc: kcal == null ? null : KcalSrc.manual,
  );

  test('links an app workout that overlaps the watch workout', () async {
    final st = await fresh();
    // app started 5 min later and finished 10 min earlier than the watch
    st.sessions.add(
      appWorkout(
        's1',
        DateTime(2026, 12, 10, 20, 14),
        DateTime(2026, 12, 10, 21, 18),
        kcal: null,
      ),
    );
    // a workout on another day must stay untouched
    st.sessions.add(
      appWorkout('s0', DateTime(2026, 12, 8, 19), DateTime(2026, 12, 8, 20)),
    );
    expect(linkWatchWorkouts(st, [miFitness, run]), 1);
    final s = st.sessions.firstWhere((x) => x.id == 's1');
    expect(s.watchId, 'hc-1');
    expect(s.durationMin, 79);
    expect(s.calories, 540); // active kcal, the big number in Mi Fitness
    expect(s.kcalSrc, KcalSrc.watch);
    expect(s.totalKcal, 711);
    expect(s.avgHr, 112);
    expect(s.maxHr, 149);
    expect(st.sessions.firstWhere((x) => x.id == 's0').watchId, isNull);
    // a second sync links nothing new and keeps values
    expect(linkWatchWorkouts(st, [miFitness, run]), 0);
    expect(s.calories, 540);
  });

  test('late heart rate fills empty fields, hand edits stay', () async {
    final st = await fresh();
    st.sessions.add(
      appWorkout(
        's1',
        DateTime(2026, 12, 10, 20, 10),
        DateTime(2026, 12, 10, 21, 20),
      ),
    );
    final early = WatchWorkout(
      id: 'hc-1',
      start: miFitness.start,
      end: miFitness.end,
      source: 'com.mi.health',
      totalKcal: 711,
    );
    linkWatchWorkouts(st, [early]);
    final s = st.sessions.single;
    expect(s.avgHr, isNull);
    expect(s.calories, 400); // typed by hand: the watch never overrides it
    linkWatchWorkouts(st, [miFitness]);
    expect(s.avgHr, 112);
    expect(s.maxHr, 149);
    expect(s.calories, 400);
    expect(s.kcalSrc, KcalSrc.manual);
  });

  test('a short overlap at the edges is not a match', () async {
    final st = await fresh();
    st.sessions.add(
      appWorkout(
        's1',
        DateTime(2026, 12, 10, 18, 0),
        DateTime(2026, 12, 10, 20, 12),
      ),
    );
    expect(linkWatchWorkouts(st, [miFitness]), 0);
  });

  test(
    'unmatched watch workout is imported and lands in the backups',
    () async {
      final st = await fresh();
      expect(unlinked(st, [miFitness, run]).length, 2);
      final s = importWatchWorkout(st, miFitness);
      expect(s.fromWatch, isTrue);
      expect(s.dayName, 'Strength training (Mi Fitness)');
      expect(unlinked(st, [miFitness, run]).map((w) => w.id), ['hc-2']);

      final sessions = AnalysisExport.sessions(st).trim().split('\n');
      expect(
        sessions.first,
        endsWith('total_kcal,avg_hr,max_hr,source,watch_app'),
      );
      expect(sessions[1], contains(',79,540,'));
      expect(sessions[1], endsWith(',711,112,149,watch_only,com.mi.health'));

      // full backup round trip keeps the watch fields
      final csv = CsvIO.export(st);
      final st2 = await fresh();
      CsvIO.import(st2, csv);
      final r = st2.sessions.single;
      expect(r.fromWatch, isTrue);
      expect(r.watchId, 'hc-1');
      expect(r.watchSource, 'com.mi.health');
      expect(
        [r.durationMin, r.calories, r.totalKcal, r.avgHr, r.maxHr],
        [79, 540, 711, 112, 149],
      );
      expect(r.kcalSrc, KcalSrc.watch);
    },
  );

  test('old v1.1 backups without watch columns still import', () async {
    final st = await fresh();
    const old =
        '# lightweight_baby_export,format=1,exported=2026-12-10T10:00:00\n'
        'record,id,parent_id,order,date,name,exercise_id,exercise_name,muscle,kind,sets,weight_kg,reps,seconds,duration_min,calories,skipped,flag,value\n'
        'session,ses_1,p,,2026-12-09T18:00:00.000,Day A,,,,,,,,,65,450,,d,2026-12-09T19:05:00.000\n';
    CsvIO.import(st, old);
    final s = st.sessions.single;
    expect(s.calories, 450);
    expect(s.totalKcal, isNull);
    expect(s.fromWatch, isFalse);
  });

  test('manual link moves the watch workout off an imported entry', () async {
    final st = await fresh();
    importWatchWorkout(st, miFitness);
    final s = appWorkout(
      's1',
      DateTime(2026, 12, 10, 12),
      DateTime(2026, 12, 10, 13),
    );
    st.sessions.add(s);
    linkByHand(st, s, miFitness);
    expect(st.sessions.length, 1);
    expect(st.sessions.single.avgHr, 112);
  });

  test(
    'incomplete watch calories wait, heart-rate estimate meanwhile',
    () async {
      final st = await fresh();
      st.settings.sex = 'male';
      st.settings.birthYear = DateTime.now().year - 30;
      st.setBodyWeight(DateTime(2026, 12, 1), 90);
      st.sessions.add(
        appWorkout(
          's1',
          DateTime(2026, 12, 17, 18, 53),
          DateTime(2026, 12, 17, 20, 16),
          kcal: null,
        ),
      );
      // Mi Fitness wrote the session and heart rate, but only 25 kcal
      final partial = WatchWorkout(
        id: 'hc-9',
        start: DateTime(2026, 12, 17, 18, 50),
        end: DateTime(2026, 12, 17, 20, 15),
        source: 'com.mi.health',
        activeKcal: 25,
        avgHr: 117,
        maxHr: 153,
      );
      expect(partial.kcal, isNull);
      linkWatchWorkouts(st, [partial]);
      final s = st.sessions.single;
      expect(s.kcalSrc, KcalSrc.hr);
      expect(s.calories, inInclusiveRange(600, 1000));
      // later the real number arrives and replaces the estimate
      final full = WatchWorkout(
        id: 'hc-9',
        start: partial.start,
        end: partial.end,
        source: 'com.mi.health',
        activeKcal: 639,
        avgHr: 117,
        maxHr: 153,
      );
      linkWatchWorkouts(st, [full]);
      expect(s.calories, 639);
      expect(s.kcalSrc, KcalSrc.watch);
    },
  );

  test('pre-1.6 data: Total becomes the one calories number', () {
    final s = Session.fromJson({
      'id': 'x',
      'start': '2026-12-17T18:53:00.000',
      'calories': 25,
      'totalKcal': 639,
      'watchId': 'hc-9',
    });
    expect(s.calories, 639);
    expect(s.kcalSrc, KcalSrc.manual);
    final t = Session.fromJson({
      'id': 'y',
      'start': '2026-12-13T19:14:00.000',
      'calories': 468,
      'watchId': 'hc-8',
    });
    expect(t.calories, 468);
    expect(t.kcalSrc, KcalSrc.watch);
  });

  test('only weighted strength lifts get the Lightweight prompt', () async {
    final st = await fresh();
    bool p(String id) => st.exercise(id).progressesByWeight;
    expect(p('bench_press'), isTrue);
    expect(p('incline_db_press'), isTrue);
    expect(p('lat_pulldown'), isTrue);
    expect(p('leg_press'), isTrue);
    expect(p('cable_crunch'), isFalse);
    expect(p('hyperextension'), isFalse);
    expect(p('leg_raises'), isFalse);
    expect(p('pullups'), isFalse);
    expect(p('plank'), isFalse);
    expect(p('farmers_walk'), isFalse);
  });

  test('calories in hourly blocks are not cut off at the workout bounds', () {
    // 684 kcal in the workout; an even split by time gives ~520
    final start = DateTime(2026, 12, 7, 19, 17);
    final end = DateTime(2026, 12, 7, 20, 46);
    final blocks = [
      KcalRecord(
        DateTime(2026, 12, 7, 19),
        DateTime(2026, 12, 7, 20),
        335, // 330 in the workout + 5 before it
      ),
      KcalRecord(
        DateTime(2026, 12, 7, 20),
        DateTime(2026, 12, 7, 21),
        358, // 354 in the workout + 4 after it
      ),
    ];
    expect(workoutKcal(start, end, blocks), closeTo(684, 20));
    // a long walk before the workout is not swallowed
    final walk = KcalRecord(
      DateTime(2026, 12, 7, 18, 22),
      DateTime(2026, 12, 7, 19, 22),
      300,
    );
    expect(workoutKcal(start, end, [walk]), lessThan(60));
    // short records simply add up; those outside do not count
    final minutes = [
      for (var i = -10; i < 100; i++)
        KcalRecord(
          start.add(Duration(minutes: i)),
          start.add(Duration(minutes: i + 1)),
          5,
        ),
    ];
    expect(workoutKcal(start, end, minutes), closeTo(89 * 5, 0.01));
  });

  test('heart-rate estimate leaves out resting energy', () async {
    final st = await fresh();
    st.settings
      ..sex = 'male'
      ..birthYear = DateTime.now().year - 30
      ..heightCm = 180;
    st.setBodyWeight(DateTime(2026, 12, 1), 80);
    final gross = kcalFromHeartRate(
      avgHr: 120,
      minutes: 60,
      sex: 'male',
      age: 30,
      weightKg: 80,
    )!;
    // Mifflin-St Jeor: 1780 kcal a day, 74 in this hour
    expect(estimateKcal(st, 120, 60), closeTo(gross - 74, 1));
  });
}
