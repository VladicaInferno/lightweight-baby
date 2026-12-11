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

  Session appWorkout(String id, DateTime start, DateTime end) => Session(
    id: id,
    planId: 'p',
    dayId: 'd',
    dayName: 'Day A',
    start: start,
    end: end,
    finished: true,
    durationMin: end.difference(start).inMinutes,
    calories: 400, // typed by hand
  );

  test('links an app workout that overlaps the watch workout', () async {
    final st = await fresh();
    // app started 5 min later and finished 10 min earlier than the watch
    st.sessions.add(
      appWorkout(
        's1',
        DateTime(2026, 12, 10, 20, 14),
        DateTime(2026, 12, 10, 21, 18),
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
    expect(s.calories, 540);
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
    expect(s.calories, 400); // watch had no active kcal yet: keep typed value
    s.totalKcal = 700; // user corrects by hand
    linkWatchWorkouts(st, [miFitness]);
    expect(s.avgHr, 112);
    expect(s.maxHr, 149);
    expect(s.totalKcal, 700);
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
}
