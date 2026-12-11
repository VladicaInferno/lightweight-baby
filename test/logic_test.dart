import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lightweight_baby/chart.dart';
import 'package:lightweight_baby/csv_io.dart';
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

  test('seed plan references only known exercises', () async {
    final st = await fresh();
    final p = st.activePlan!;
    expect(p.days.length, 3);
    expect(p.days[0].items.length, 12);
    for (final d in p.days) {
      for (final it in d.items) {
        expect(st.hasExercise(it.exerciseId), isTrue, reason: it.exerciseId);
      }
    }
  });

  test('workout flow: last result + rotation A->B->C->A', () async {
    final st = await fresh();
    final p = st.activePlan!;
    expect(p.nextDay, 0);
    for (var round = 0; round < 4; round++) {
      final di = p.nextDay;
      final s = st.startSession(p, di);
      st.recordEntry(
        s,
        SetEntry(
          id: newId('set'),
          exerciseId: 'lateral_raise',
          weight: 15.0 + round,
          reps: 12,
          time: DateTime.now(),
        ),
      );
      st.finishActive(durationMin: 60, calories: 400);
      expect(p.nextDay, (di + 1) % 3);
    }
    expect(st.sessions.length, 4);
    expect(st.lastResult('lateral_raise')!.$1.weight, 18);
    expect(st.history('lateral_raise').length, 4);
  });

  test('CSV round trip preserves data', () async {
    final st = await fresh();
    final p = st.activePlan!;
    final s = st.startSession(p, 0);
    st.recordEntry(
      s,
      SetEntry(
        id: 'set1',
        exerciseId: 'bench_press',
        weight: 72.5,
        reps: 8,
        time: DateTime(2026, 12, 1, 18),
      ),
    );
    st.recordEntry(
      s,
      SetEntry(
        id: 'set2',
        exerciseId: 'plank',
        seconds: 75,
        time: DateTime(2026, 12, 1, 19),
      ),
    );
    st.recordEntry(
      s,
      SetEntry(
        id: 'set3',
        exerciseId: 'squat',
        skipped: true,
        time: DateTime(2026, 12, 1, 19),
      ),
    );
    st.finishActive(durationMin: 70, calories: 512);
    final custom = st.addCustomExercise(
      'Neck curl, "special"',
      'Other',
      ExKind.weight,
    );
    p.days[1].items.add(
      PlanItem(id: 'x1', exerciseId: custom.id, weight: 5, reps: 20),
    );
    st.setBodyWeight(DateTime(2026, 12, 1), 84.3);
    st.setBodyWeight(DateTime(2026, 12, 2), 84.1);
    st.settings.reminderOn = true;
    st.settings.reminderHour = 11;

    final csv = CsvIO.export(st);
    expect(
      csv.split('\n').first,
      startsWith('# lightweight_baby_export,format=1'),
    );

    // import into an empty store
    st.resetForTest();
    final r = CsvIO.import(st, csv);
    expect(r.sessions, 1);
    expect(st.sessions.single.durationMin, 70);
    expect(st.sessions.single.calories, 512);
    final e = st.sessions.single.entryFor('bench_press')!;
    expect(e.weight, 72.5);
    expect(e.reps, 8);
    expect(st.sessions.single.entryFor('plank')!.seconds, 75);
    expect(st.sessions.single.entryFor('squat')!.skipped, isTrue);
    expect(st.plans.single.days.length, 3);
    expect(st.plans.single.days[1].items.last.exerciseId, custom.id);
    expect(st.exercise(custom.id).name, 'Neck curl, "special"');
    expect(st.bodyWeights.map((b) => b.kg), [84.3, 84.1]);
    expect(st.settings.reminderOn, isTrue);
    expect(st.settings.reminderHour, 11);
    expect(st.settings.activePlanId, st.plans.single.id);

    // importing again merges (no duplicates)
    CsvIO.import(st, csv);
    expect(st.sessions.length, 1);
    expect(st.bodyWeights.length, 2);
  });

  test(
    'CSV import tolerates unknown columns, reordered columns and records',
    () {
      final st = AppStore.instance..resetForTest();
      const text =
          'kind,record,date,weight_kg,future_col\n'
          ',bodyweight,2026-11-30,90.5,zzz\n'
          ',nutrition,2026-11-30,,whatever\n';
      final r = CsvIO.import(st, text);
      expect(r.bodyWeights, 1);
      expect(st.bodyWeights.single.kg, 90.5);
    },
  );

  test('moving average', () {
    final pts = [
      for (var i = 0; i < 10; i++)
        TrendPoint(DateTime(2026, 1, 1 + i), 80.0 + i),
    ];
    final avg = movingAverage(pts);
    expect(avg.first.value, 80);
    expect(
      avg.last.value,
      closeTo((83 + 84 + 85 + 86 + 87 + 88 + 89) / 7, 1e-9),
    );
  });

  test('data persists to disk and reloads', () async {
    final dir = await Directory.systemTemp.createTemp('lwb');
    final st = AppStore.instance..resetForTest();
    await st.load(dir: dir, libraryJson: lib);
    st.setBodyWeight(DateTime(2026, 12, 5), 83.0);
    await st.save();
    st.resetForTest();
    await st.load(dir: dir, libraryJson: lib);
    expect(st.bodyWeights.single.kg, 83.0);
    expect(st.plans.length, 1);
  });

  test('plan day letters', () {
    expect(Plan.letter(0), 'A');
    expect(Plan.letter(25), 'Z');
    expect(Plan.letter(26), 'AA');
  });

  test(
    'first run: welcome pending, sample plan has no personal weights',
    () async {
      final st = await fresh();
      expect(st.settings.onboarded, isFalse);
      expect(st.settings.seenHints, isEmpty);
      for (final d in st.activePlan!.days) {
        for (final it in d.items) {
          // only "0 extra kg" on bodyweight moves, no real kg
          expect(
            it.weight == null || it.weight == 0,
            isTrue,
            reason: it.exerciseId,
          );
        }
      }
    },
  );

  test('data saved before v1.4 skips the welcome', () {
    final old = AppSettings.fromJson({'reminderOn': true, 'language': 'uk'});
    expect(old.onboarded, isTrue);
    final s = AppSettings.fromJson(AppSettings(seenHints: ['train']).toJson());
    expect(s.onboarded, isFalse);
    expect(s.seenHints, ['train']);
  });

  test('tips and welcome state are not part of the CSV backup', () async {
    final st = await fresh();
    st.settings
      ..onboarded = true
      ..seenHints = ['train', 'food'];
    final csv = CsvIO.export(st);
    expect(csv.contains('seenHints'), isFalse);
    expect(csv.contains('onboarded'), isFalse);
    st.settings
      ..onboarded = false
      ..seenHints = [];
    CsvIO.import(st, csv);
    expect(st.settings.onboarded, isFalse);
  });
}
