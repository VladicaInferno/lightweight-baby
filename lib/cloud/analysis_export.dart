import 'package:intl/intl.dart';

import '../store.dart';

/// Flat, analysis-friendly CSV files written next to the full backup on
/// Google Drive. They are read-only views of the data (the app never imports
/// them); the full backup CSV is the one to restore from.
///
/// Every file has a plain header row, one record per line, ISO dates,
/// kilograms, and no comment lines, so any spreadsheet or AI agent can read it.
class AnalysisExport {
  static final _date = DateFormat('yyyy-MM-dd');
  static final _time = DateFormat('HH:mm');

  /// One row per exercise per workout (the app logs one working set each).
  static String workouts(AppStore st) {
    final rows = <List<Object?>>[
      [
        'date',
        'time',
        'session_id',
        'plan',
        'day',
        'exercise',
        'muscle',
        'type',
        'weight_kg',
        'reps',
        'seconds',
        'est_1rm_kg',
        'volume_kg',
        'skipped',
        'session_duration_min',
        'session_calories',
        'session_total_kcal',
        'session_avg_hr',
        'session_max_hr',
      ],
    ];
    for (final s in st.sessions) {
      final plan = st.plan(s.planId)?.name ?? '';
      for (final e in s.entries) {
        final ex = st.exercise(e.exerciseId);
        final vol = (e.weight != null && e.reps != null && !e.skipped)
            ? e.weight! * e.reps!
            : null;
        rows.add([
          _date.format(s.start),
          _time.format(e.time),
          s.id,
          plan,
          s.dayName,
          ex.name,
          ex.muscle,
          ex.kind.name,
          e.skipped ? null : e.weight,
          e.skipped ? null : e.reps,
          e.skipped ? null : e.seconds,
          e.skipped ? null : e.e1rm,
          vol,
          e.skipped ? 1 : 0,
          s.durationMin,
          s.calories,
          s.totalKcal,
          s.avgHr,
          s.maxHr,
        ]);
      }
    }
    return _csv(rows);
  }

  /// One row per finished workout.
  static String sessions(AppStore st) {
    final rows = <List<Object?>>[
      [
        'date',
        'start',
        'end',
        'plan',
        'day',
        'exercises_done',
        'exercises_skipped',
        'total_volume_kg',
        'duration_min',
        'calories',
        'session_id',
        'total_kcal',
        'avg_hr',
        'max_hr',
        'source',
        'watch_app',
      ],
    ];
    for (final s in st.sessions) {
      var done = 0, skipped = 0;
      double vol = 0;
      for (final e in s.entries) {
        if (e.skipped) {
          skipped++;
        } else {
          done++;
          if (e.weight != null && e.reps != null) vol += e.weight! * e.reps!;
        }
      }
      rows.add([
        _date.format(s.start),
        _time.format(s.start),
        s.end == null ? null : _time.format(s.end!),
        st.plan(s.planId)?.name ?? '',
        s.dayName,
        done,
        skipped,
        vol,
        s.durationMin,
        s.calories,
        s.id,
        s.totalKcal,
        s.avgHr,
        s.maxHr,
        s.fromWatch ? 'watch_only' : (s.watchId != null ? 'app+watch' : 'app'),
        s.watchSource,
      ]);
    }
    return _csv(rows);
  }

  /// Daily body weight with a trailing 7-day average (of logged days).
  static String bodyWeight(AppStore st) {
    final rows = <List<Object?>>[
      ['date', 'weight_kg', 'avg_7d_kg'],
    ];
    final list = st.bodyWeights;
    for (var i = 0; i < list.length; i++) {
      final from = list[i].date.subtract(const Duration(days: 6));
      double sum = 0;
      var n = 0;
      for (var j = i; j >= 0 && !list[j].date.isBefore(from); j--) {
        sum += list[j].kg;
        n++;
      }
      rows.add([_date.format(list[i].date), list[i].kg, sum / n]);
    }
    return _csv(rows);
  }

  /// Plain-language description of the folder, for people and AI agents.
  static String readme(DateTime at) =>
      '''
# Lightweight Baby – Google Drive backup

Written automatically by the Lightweight Baby app (Android, strength training
tracker). Last update: ${at.toIso8601String()} (phone local time).
Units: kilograms, minutes, kcal. Dates are the phone's local dates.

## Files

- `workouts.csv` – one row per exercise per workout. The app logs ONE working
  set per exercise (warm-ups are not logged).
  Columns: date, time, session_id, plan, day (workout day name, e.g. "Day A"),
  exercise, muscle, type (`weight` = barbell/dumbbell/machine,
  `bodyweight` = weight_kg is extra load and may be empty, `time` = hold in
  seconds), weight_kg, reps, seconds, est_1rm_kg (Epley: w × (1 + reps/30)),
  volume_kg (weight × reps), skipped (1 = exercise skipped that day),
  session_duration_min, session_calories (active kcal), session_total_kcal,
  session_avg_hr, session_max_hr (bpm) – from the smartwatch, may be empty.
- `sessions.csv` – one row per finished workout: date, start, end, plan, day,
  exercises_done, exercises_skipped, total_volume_kg, duration_min,
  calories (active kcal), session_id, total_kcal (active + resting),
  avg_hr, max_hr (bpm), source, watch_app.
  Watch data comes from Android Health Connect (e.g. Mi Fitness / Xiaomi
  watch "Strength" workouts), matched to the app workout by time overlap,
  or typed in by hand. source: `app` = logged in the app only,
  `app+watch` = logged in the app and linked to a watch workout,
  `watch_only` = a watch workout imported without sets (exercises_done = 0).
- `body_weight.csv` – morning body weight: date, weight_kg, avg_7d_kg
  (average of the entries in the last 7 days).
- `lightweight_baby_backup.csv` – full backup of everything (plans, settings,
  history). This is the file to import back into the app. Format: first line
  is a `#` comment, then a header; the `record` column tells the row type.
- `history/backup_YYYY-MM-DD.csv` – one full backup per day, kept as history.

## How progress works in the app

Plans have days A/B/C… that rotate in order. For each exercise the app shows
the previous result and the user adds weight (+2 / +2.5 / +5 kg) or reps.
Progressive overload = rising weight_kg or reps at the same weight, i.e. a
rising est_1rm_kg per exercise over time.
''';

  static String _csv(List<List<Object?>> rows) {
    final sb = StringBuffer();
    for (final r in rows) {
      sb.writeln(r.map(_cell).join(','));
    }
    return sb.toString();
  }

  static String _cell(Object? v) {
    if (v == null) return '';
    var s = v is double ? _num(v) : v.toString();
    if (s.contains(RegExp(r'[",\n\r]'))) {
      s = '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  static String _num(double v) {
    final s = v.toStringAsFixed(2);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}
