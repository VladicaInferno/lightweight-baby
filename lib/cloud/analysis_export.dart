import 'package:intl/intl.dart';

import '../food/nutrition.dart';
import '../health/health_data.dart';
import '../health/watch_match.dart';
import '../models.dart';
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

  /// Drive file names of the meal photos: `YYYY-MM-DD_HH-MM_<meal>.jpg`
  /// (the time the meal was eaten / photographed), `_2`, `_3`… when two
  /// photos share a minute.
  static Map<String, String> photoNames(AppStore st) {
    final out = <String, String>{};
    final used = <String>{};
    final f = DateFormat('yyyy-MM-dd_HH-mm');
    for (final m in st.meals) {
      if (m.photo == null) continue;
      final base = '${f.format(m.time)}_${m.type.name}';
      var name = '$base.jpg';
      for (var i = 2; used.contains(name); i++) {
        name = '${base}_$i.jpg';
      }
      used.add(name);
      out[m.id] = name;
    }
    return out;
  }

  /// One row per meal.
  static String food(AppStore st) {
    final photos = photoNames(st);
    final rows = <List<Object?>>[
      [
        'date',
        'time',
        'meal',
        'dish',
        'kcal',
        'protein_g',
        'fat_g',
        'carbs_g',
        'items',
        'photo_file',
        'source',
        'ai_model',
        'ai_confidence',
        'ai_note',
        'user_note',
        'meal_id',
      ],
    ];
    for (final m in st.meals) {
      rows.add([
        _date.format(m.time),
        _time.format(m.time),
        m.type.name,
        m.name,
        m.kcal.roundToDouble(),
        m.protein,
        m.fat,
        m.carbs,
        m.itemsText(),
        photos[m.id] == null ? null : 'food/${photos[m.id]}',
        m.source,
        m.model,
        m.confidence,
        m.aiNote,
        m.note,
        m.id,
      ]);
    }
    return _csv(rows);
  }

  /// One row per day: eaten vs burned.
  static String dailyNutrition(AppStore st) {
    final n = Nutrition(st);
    final days = <DateTime>{
      for (final m in st.meals) dateOnly(m.time),
      for (final e in st.dayEnergy.values) dateOnly(e.date),
    }.toList()..sort();
    final rows = <List<Object?>>[
      [
        'date',
        'meals',
        'eaten_kcal',
        'protein_g',
        'fat_g',
        'carbs_g',
        'bmr_kcal',
        'active_kcal',
        'steps',
        'burned_kcal',
        'balance_kcal',
        'burned_from',
        'body_weight_kg',
        'day_complete',
      ],
    ];
    for (final d in days) {
      final b = n.day(d);
      rows.add([
        _date.format(d),
        b.eaten.meals,
        b.eaten.kcal.roundToDouble(),
        b.eaten.protein,
        b.eaten.fat,
        b.eaten.carbs,
        b.bmr?.roundToDouble(),
        b.activeKcal,
        b.steps,
        b.burned?.roundToDouble(),
        b.balance?.roundToDouble(),
        b.source.name,
        n.weightOn(d),
        b.complete ? 1 : 0,
      ]);
    }
    return _csv(rows);
  }

  /// One row per day of Health Connect data (v1.5).
  static String healthDaily(AppStore st) {
    final rows = <List<Object?>>[
      ['date', for (final (k, _) in HealthDay.columns) k, 'sources'],
    ];
    final days = st.healthDays.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    for (final d in days) {
      rows.add([
        _date.format(d.date),
        for (final (k, _) in HealthDay.columns) _round(k, d.v[k]),
        d.sources,
      ]);
    }
    return _csv(rows);
  }

  static double? _round(String key, double? v) {
    if (v == null) return null;
    return switch (key) {
      'distance_km' || 'water_l' => double.parse(v.toStringAsFixed(2)),
      'weight_kg' ||
      'body_fat_pct' ||
      'spo2_pct' ||
      'respiratory_rate' ||
      'hrv_rmssd_ms' => double.parse(v.toStringAsFixed(1)),
      _ => v.roundToDouble(),
    };
  }

  /// One row per sleep session (a night or a nap).
  static String sleep(AppStore st) {
    final rows = <List<Object?>>[
      [
        'date',
        'start',
        'end',
        'in_bed_min',
        'asleep_min',
        'deep_min',
        'light_min',
        'rem_min',
        'awake_min',
        'unspecified_sleep_min',
        'source',
      ],
    ];
    final list = st.sleeps.values.toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    for (final n in list) {
      rows.add([
        _date.format(n.day),
        '${_date.format(n.start)} ${_time.format(n.start)}',
        '${_date.format(n.end)} ${_time.format(n.end)}',
        n.inBedMin,
        n.sleepMin,
        n.deepMin,
        n.lightMin,
        n.remMin,
        n.awakeMin,
        n.asleepMin,
        appLabel(n.source),
      ]);
    }
    return _csv(rows);
  }

  /// Every workout recorded by the watch / other apps, any sport.
  static String watchWorkouts(AppStore st) {
    final linked = {
      for (final s in st.sessions)
        if (s.watchId != null) s.watchId!: s.id,
    };
    final rows = <List<Object?>>[
      [
        'date',
        'start',
        'end',
        'type',
        'duration_min',
        'active_kcal',
        'total_kcal',
        'avg_hr',
        'max_hr',
        'source',
        'app_session_id',
      ],
    ];
    final list = st.hcWorkouts.values.toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    for (final w in list) {
      rows.add([
        _date.format(w.start),
        _time.format(w.start),
        _time.format(w.end),
        w.type.toLowerCase(),
        w.durationMin,
        w.activeKcal,
        w.totalKcal,
        w.avgHr,
        w.maxHr,
        w.sourceLabel,
        linked[w.id],
      ]);
    }
    return _csv(rows);
  }

  /// The raw calorie records behind the watch workouts, as the watch app
  /// wrote them ([recs]: workout id → workout start and its records).
  static String watchKcalRecords(
    Map<String, (DateTime, List<KcalRecord>)> recs,
  ) {
    final rows = <List<Object?>>[
      [
        'workout_date',
        'workout_start',
        'start',
        'end',
        'active_kcal',
        'source',
      ],
    ];
    final list = recs.values.toList()..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (start, rs) in list) {
      for (final r in rs.toList()..sort((a, b) => a.start.compareTo(b.start))) {
        rows.add([
          _date.format(start),
          _time.format(start),
          r.start.toIso8601String(),
          r.end.toIso8601String(),
          r.kcal,
          appLabel(r.source),
        ]);
      }
    }
    return _csv(rows);
  }

  /// Food other apps wrote to Health Connect (not the app's own meals).
  static String healthFood(AppStore st) {
    final rows = <List<Object?>>[
      [
        'date',
        'time',
        'meal',
        'name',
        'kcal',
        'protein_g',
        'fat_g',
        'carbs_g',
        'source',
      ],
    ];
    final list = st.hcFoods.values.toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    for (final f in list) {
      rows.add([
        _date.format(f.time),
        _time.format(f.time),
        f.meal,
        f.name,
        f.kcal?.roundToDouble(),
        f.protein,
        f.fat,
        f.carbs,
        appLabel(f.source),
      ]);
    }
    return _csv(rows);
  }

  /// The person's profile and goal, for the coach.
  static String profile(AppStore st) {
    final s = st.settings;
    final n = Nutrition(st);
    final rows = <List<Object?>>[
      ['key', 'value'],
      ['sex', s.sex],
      ['birth_year', s.birthYear > 0 ? s.birthYear : null],
      ['age', n.age],
      ['height_cm', s.heightCm > 0 ? s.heightCm : null],
      ['body_weight_kg_7d_avg', n.weightOn(DateTime.now())],
      ['activity_level', s.activity],
      ['goal', s.goal],
      ['goal_rate_kg_per_week', s.goalRateG / 1000],
      ['bmr_kcal', n.bmrOn(DateTime.now())?.roundToDouble()],
      ['expected_burn_kcal', n.expectedBurn()?.roundToDouble()],
      ['daily_target_kcal', n.target()?.roundToDouble()],
      ['target_set_by_hand', s.kcalTarget > 0 ? 1 : 0],
      ['protein_target_g', n.proteinTarget()?.roundToDouble()],
    ];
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
  session_duration_min, session_calories (calories burned, the one number shown in the app),
  session_total_kcal (raw watch total),
  session_avg_hr, session_max_hr (bpm) – from the smartwatch, may be empty.
- `sessions.csv` – one row per finished workout: date, start, end, plan, day,
  exercises_done, exercises_skipped, total_volume_kg, duration_min,
  calories (calories burned in the workout: from the watch, typed by hand
  or, when the watch gave none, estimated from heart rate), session_id,
  total_kcal (raw watch total, active + resting, often empty),
  avg_hr, max_hr (bpm), source, watch_app.
  Watch data comes from Android Health Connect (e.g. Mi Fitness / Xiaomi
  watch "Strength" workouts), matched to the app workout by time overlap,
  or typed in by hand. source: `app` = logged in the app only,
  `app+watch` = logged in the app and linked to a watch workout,
  `watch_only` = a watch workout imported without sets (exercises_done = 0).
- `body_weight.csv` – morning body weight: date, weight_kg, avg_7d_kg
  (average of the entries in the last 7 days).
- `food.csv` – one row per meal: date, time, meal (breakfast / lunch /
  dinner / snack), dish, kcal, protein_g, fat_g, carbs_g, items (each food
  with grams and kcal, `;`-separated), photo_file (path of the photo in this
  folder, empty when the meal was typed in), source (`photo` = estimated by
  Claude from a photo, `text` = from a typed description, `manual` = numbers
  typed by hand), ai_model, ai_confidence (low/medium/high), ai_note, user_note
  (what the user told Claude, e.g. weights), meal_id. Numbers are Claude's
  estimate, possibly corrected by the user before saving.
- `food/YYYY-MM-DD_HH-MM_<meal>.jpg` – the meal photos, named by the date and
  time the meal was eaten (phone local time). A photo that is not listed in
  food.csv belongs to a meal that was deleted later.
- `daily_nutrition.csv` – one row per day: meals, eaten_kcal, protein_g,
  fat_g, carbs_g, bmr_kcal (resting energy, Mifflin-St Jeor from the
  profile), active_kcal and steps (from the watch via Health Connect),
  burned_kcal, balance_kcal (eaten − burned; negative = deficit), burned_from
  (`watch` = BMR + active kcal measured by the watch, `estimate` =
  BMR × activity factor, `none` = profile not filled in), body_weight_kg
  (7-day average), day_complete (0 = today, still running). A day with few
  meals logged probably has meals missing.
- `health_daily.csv` – one row per day from Android Health Connect (data
  the watch / phone apps write there; empty cell = no data that day):
${HealthDay.columns.map((c) => '  ${c.$1} (${c.$2})').join(',\n')},
  sources (apps the data came from). Steps, distance and calories are Health
  Connect totals (no double counting between phone and watch).
- `sleep.csv` – one row per sleep session: date (the morning of waking up),
  start, end, in_bed_min, asleep_min, deep_min, light_min, rem_min,
  awake_min, unspecified_sleep_min (asleep, stage unknown), source.
- `watch_workouts.csv` – every workout the watch recorded, any sport
  (walks, runs, strength…): date, start, end, type, duration_min,
  active_kcal, total_kcal, avg_hr, max_hr, source, app_session_id (the
  session in sessions.csv it was linked to, empty if none).
- `watch_kcal_records.csv` – raw active-calorie records behind those workouts
  (last 30 days), for checking a workout's calories.
- `health_food.csv` – food logged in OTHER apps that write to Health Connect
  (not the meals of this app, those are in food.csv): date, time, meal,
  name, kcal, protein_g, fat_g, carbs_g, source.
- `profile.csv` – sex, age, height, activity level, goal (cut / maintain /
  bulk), planned rate kg per week, BMR, daily kcal target, protein target.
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
