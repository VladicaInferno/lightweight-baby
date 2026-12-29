import 'dart:convert';

import 'food/meal.dart';
import 'food/my_food.dart';
import 'models.dart';
import 'store.dart';

/// Versioned single-file CSV backup.
///
/// Format (v1):
///   line 1: `# lightweight_baby_export,format=1,exported=<iso>`
///   line 2: header with the column names below.
///   then one row per record; the `record` column says what it is.
///
/// Readers must look columns up by header name, ignore unknown columns and
/// unknown record types, and treat missing columns as empty. That keeps old
/// files readable by new app versions and the other way round.
/// Import is a merge: rows with an existing id replace it, new ids are added.
class CsvIO {
  static const formatVersion = 1;
  static const columns = [
    'record',
    'id',
    'parent_id',
    'order',
    'date',
    'name',
    'exercise_id',
    'exercise_name',
    'muscle',
    'kind',
    'sets',
    'weight_kg',
    'reps',
    'seconds',
    'duration_min',
    'calories',
    'skipped',
    'flag',
    'value',
    // added in app v1.2 (still format 1: old readers ignore them)
    'total_kcal',
    'avg_hr',
    'max_hr',
    'watch_id',
    'watch_source',
    'source',
    // added in app v1.3 (food log)
    'protein_g',
    'fat_g',
    'carbs_g',
    // added in app v1.6: where 'calories' came from (watch / hr / manual)
    'kcal_src',
  ];

  // ----------------------------------------------------------------- export

  static String export(AppStore st) {
    final rows = <Map<String, Object?>>[];
    rows.add({'record': 'meta', 'name': 'format', 'value': formatVersion});
    rows.add({'record': 'meta', 'name': 'app', 'value': 'Lightweight Baby'});

    for (final e in st.customExercises) {
      rows.add({
        'record': 'exercise',
        'id': e.id,
        'name': e.name,
        'muscle': e.muscle,
        'kind': e.kind.name,
      });
    }
    for (final p in st.plans) {
      rows.add({
        'record': 'plan',
        'id': p.id,
        'name': p.name,
        'order': p.nextDay,
        'flag': p.id == st.settings.activePlanId ? 'active' : '',
      });
      for (var di = 0; di < p.days.length; di++) {
        final d = p.days[di];
        rows.add({
          'record': 'plan_day',
          'id': d.id,
          'parent_id': p.id,
          'order': di,
          'name': d.name,
        });
        for (var ii = 0; ii < d.items.length; ii++) {
          final it = d.items[ii];
          rows.add({
            'record': 'plan_item',
            'id': it.id,
            'parent_id': d.id,
            'order': ii,
            'exercise_id': it.exerciseId,
            'exercise_name': st.exercise(it.exerciseId).name,
            'sets': it.sets,
            'weight_kg': it.weight,
            'reps': it.reps,
            'seconds': it.seconds,
            'value': it.note,
          });
        }
      }
    }
    for (final s in st.sessions) {
      rows.add({
        'record': 'session',
        'id': s.id,
        'parent_id': s.planId,
        'date': s.start.toIso8601String(),
        'name': s.dayName,
        'duration_min': s.durationMin,
        'calories': s.calories,
        'flag': s.dayId,
        'value': s.end?.toIso8601String(),
        'total_kcal': s.totalKcal,
        'avg_hr': s.avgHr,
        'max_hr': s.maxHr,
        'watch_id': s.watchId,
        'watch_source': s.watchSource,
        'source': s.fromWatch ? 'watch' : 'app',
        'kcal_src': s.kcalSrc,
      });
      for (var i = 0; i < s.entries.length; i++) {
        final e = s.entries[i];
        rows.add({
          'record': 'set',
          'id': e.id,
          'parent_id': s.id,
          'order': i,
          'date': e.time.toIso8601String(),
          'exercise_id': e.exerciseId,
          'exercise_name': st.exercise(e.exerciseId).name,
          'muscle': st.exercise(e.exerciseId).muscle,
          'weight_kg': e.weight,
          'reps': e.reps,
          'seconds': e.seconds,
          'skipped': e.skipped ? 1 : 0,
        });
      }
    }
    for (final b in st.bodyWeights) {
      rows.add({
        'record': 'bodyweight',
        'date': dateKey(b.date),
        'weight_kg': b.kg,
      });
    }
    for (final m in st.meals) {
      rows.add({
        'record': 'meal',
        'id': m.id,
        'date': m.time.toIso8601String(),
        'name': m.name,
        'flag': m.type.name,
        'calories': m.kcal.round(),
        'protein_g': m.protein,
        'fat_g': m.fat,
        'carbs_g': m.carbs,
        'source': m.source,
        'value': jsonEncode(m.toJson()),
      });
    }
    for (final f in st.myFoods) {
      rows.add({
        'record': 'my_food',
        'id': f.id,
        'name': f.name,
        'calories': f.kcal.round(),
        'protein_g': f.protein,
        'fat_g': f.fat,
        'carbs_g': f.carbs,
        'value': jsonEncode(f.toJson()),
      });
    }
    st.settings.toJson().forEach((k, v) {
      // per-phone UI state, not data
      if (k == 'activePlanId' || k == 'onboarded' || k == 'seenHints') return;
      rows.add({'record': 'setting', 'name': k, 'value': v});
    });

    final sb = StringBuffer()
      ..writeln(
        '# lightweight_baby_export,format=$formatVersion,exported=${DateTime.now().toIso8601String()}',
      )
      ..writeln(columns.join(','));
    for (final r in rows) {
      sb.writeln(columns.map((c) => _cell(r[c])).join(','));
    }
    return sb.toString();
  }

  static String _cell(Object? v) {
    if (v == null) return '';
    var s = v is double ? fmtKg(v) : v.toString();
    if (s.contains(RegExp(r'[",\n\r]'))) {
      s = '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  // ----------------------------------------------------------------- import

  static List<List<String>> parse(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var inQuotes = false;
    var i = 0;
    if (text.startsWith('﻿')) i = 1;
    while (i < text.length) {
      final c = text[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          cell.write(c);
        }
      } else if (c == '"') {
        inQuotes = true;
      } else if (c == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(cell.toString());
        cell.clear();
        rows.add(row);
        row = <String>[];
      } else {
        cell.write(c);
      }
      i++;
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  /// Merges the file into the store. Returns a short human summary.
  static ImportResult import(AppStore st, String text) {
    final all = parse(text)
        .where((r) => !(r.length == 1 && r[0].trim().isEmpty))
        .toList();
    var start = 0;
    int fileFormat = 1;
    while (start < all.length &&
        all[start].isNotEmpty &&
        all[start][0].startsWith('#')) {
      final m = RegExp(r'format=(\d+)').firstMatch(all[start].join(','));
      if (m != null) fileFormat = int.parse(m.group(1)!);
      start++;
    }
    if (start >= all.length) {
      throw const FormatException('The file is empty.');
    }
    final header = all[start].map((h) => h.trim().toLowerCase()).toList();
    if (!header.contains('record')) {
      throw const FormatException(
        'Not a Lightweight Baby export (no "record" column).',
      );
    }
    final recs = <Map<String, String>>[];
    for (final r in all.skip(start + 1)) {
      final m = <String, String>{};
      for (var i = 0; i < header.length && i < r.length; i++) {
        m[header[i]] = r[i];
      }
      recs.add(m);
    }

    String g(Map<String, String> m, String k) => (m[k] ?? '').trim();
    double? gd(Map<String, String> m, String k) =>
        double.tryParse(g(m, k).replaceAll(',', '.'));
    int? gi(Map<String, String> m, String k) {
      final v = g(m, k);
      return int.tryParse(v) ?? double.tryParse(v)?.round();
    }

    final res = ImportResult(fileFormat);

    // custom exercises
    for (final m in recs.where((m) => g(m, 'record') == 'exercise')) {
      final id = g(m, 'id');
      if (id.isEmpty) continue;
      st.putCustomExercise(
        Exercise(
          id: id,
          name: g(m, 'name').isEmpty ? id : g(m, 'name'),
          muscle: g(m, 'muscle').isEmpty ? 'Other' : g(m, 'muscle'),
          kind: exKindFrom(g(m, 'kind')),
          custom: true,
        ),
      );
      res.exercises++;
    }

    // plans
    String? activeId;
    final planMap = <String, Plan>{};
    for (final m in recs.where((m) => g(m, 'record') == 'plan')) {
      final id = g(m, 'id');
      if (id.isEmpty) continue;
      planMap[id] = Plan(
        id: id,
        name: g(m, 'name'),
        nextDay: gi(m, 'order') ?? 0,
      );
      if (g(m, 'flag') == 'active') activeId = id;
    }
    final dayMap = <String, (PlanDay, int)>{};
    final dayParent = <String, String>{};
    for (final m in recs.where((m) => g(m, 'record') == 'plan_day')) {
      final id = g(m, 'id');
      if (id.isEmpty) continue;
      dayMap[id] = (PlanDay(id: id, name: g(m, 'name')), gi(m, 'order') ?? 0);
      dayParent[id] = g(m, 'parent_id');
    }
    final itemsByDay = <String, List<(PlanItem, int)>>{};
    for (final m in recs.where((m) => g(m, 'record') == 'plan_item')) {
      final exId = g(m, 'exercise_id');
      if (exId.isEmpty) continue;
      _ensureExercise(st, exId, g(m, 'exercise_name'), res);
      itemsByDay.putIfAbsent(g(m, 'parent_id'), () => []).add((
        PlanItem(
          id: g(m, 'id').isEmpty ? newId('item') : g(m, 'id'),
          exerciseId: exId,
          sets: gi(m, 'sets') ?? 3,
          weight: gd(m, 'weight_kg'),
          reps: gi(m, 'reps'),
          seconds: gi(m, 'seconds'),
          note: g(m, 'value'),
        ),
        gi(m, 'order') ?? 0,
      ));
    }
    itemsByDay.forEach((dayId, list) {
      list.sort((a, b) => a.$2.compareTo(b.$2));
      dayMap[dayId]?.$1.items = list.map((e) => e.$1).toList();
    });
    final daysByPlan = <String, List<(PlanDay, int)>>{};
    dayMap.forEach((id, d) {
      daysByPlan.putIfAbsent(dayParent[id]!, () => []).add(d);
    });
    planMap.forEach((id, p) {
      final ds = daysByPlan[id] ?? [];
      ds.sort((a, b) => a.$2.compareTo(b.$2));
      p.days = ds.map((e) => e.$1).toList();
      if (p.days.isNotEmpty) p.nextDay = p.nextDay.clamp(0, p.days.length - 1);
      final i = st.plans.indexWhere((x) => x.id == id);
      if (i >= 0) {
        st.plans[i] = p;
      } else {
        st.plans.add(p);
      }
      res.plans++;
    });
    if (activeId != null) st.settings.activePlanId = activeId;

    // sessions + sets
    final setsBySession = <String, List<(SetEntry, int)>>{};
    for (final m in recs.where((m) => g(m, 'record') == 'set')) {
      final exId = g(m, 'exercise_id');
      if (exId.isEmpty) continue;
      _ensureExercise(
        st,
        exId,
        g(m, 'exercise_name'),
        res,
        muscle: g(m, 'muscle'),
      );
      final t = DateTime.tryParse(g(m, 'date')) ?? DateTime.now();
      setsBySession.putIfAbsent(g(m, 'parent_id'), () => []).add((
        SetEntry(
          id: g(m, 'id').isEmpty ? newId('set') : g(m, 'id'),
          exerciseId: exId,
          weight: gd(m, 'weight_kg'),
          reps: gi(m, 'reps'),
          seconds: gi(m, 'seconds'),
          skipped:
              g(m, 'skipped') == '1' || g(m, 'skipped').toLowerCase() == 'true',
          time: t,
        ),
        gi(m, 'order') ?? 0,
      ));
    }
    for (final m in recs.where((m) => g(m, 'record') == 'session')) {
      final id = g(m, 'id');
      final start = DateTime.tryParse(g(m, 'date'));
      if (id.isEmpty || start == null) continue;
      final sets = setsBySession[id] ?? [];
      sets.sort((a, b) => a.$2.compareTo(b.$2));
      final s = Session(
        id: id,
        planId: g(m, 'parent_id'),
        dayId: g(m, 'flag'),
        dayName: g(m, 'name'),
        start: start,
        end: DateTime.tryParse(g(m, 'value')),
        durationMin: gi(m, 'duration_min'),
        calories: gi(m, 'calories'),
        totalKcal: gi(m, 'total_kcal'),
        avgHr: gi(m, 'avg_hr'),
        maxHr: gi(m, 'max_hr'),
        watchId: g(m, 'watch_id').isEmpty ? null : g(m, 'watch_id'),
        watchSource: g(m, 'watch_source').isEmpty ? null : g(m, 'watch_source'),
        fromWatch: g(m, 'source') == 'watch',
        finished: true,
        entries: sets.map((e) => e.$1).toList(),
      );
      s.exerciseOrder = s.entries.map((e) => e.exerciseId).toList();
      final src = g(m, 'kcal_src');
      if (src.isEmpty) {
        s.migrateKcal();
      } else {
        s.kcalSrc = src;
      }
      st.sessions.removeWhere((x) => x.id == id);
      st.sessions.add(s);
      res.sessions++;
    }
    st.sessions.sort((a, b) => a.start.compareTo(b.start));

    // body weight
    for (final m in recs.where((m) => g(m, 'record') == 'bodyweight')) {
      final d = DateTime.tryParse(g(m, 'date'));
      final kg = gd(m, 'weight_kg');
      if (d == null || kg == null) continue;
      final day = dateOnly(d);
      st.bodyWeights.removeWhere((e) => e.date == day);
      st.bodyWeights.add(BodyWeightEntry(date: day, kg: kg));
      res.bodyWeights++;
    }
    st.bodyWeights.sort((a, b) => a.date.compareTo(b.date));

    // meals (photos themselves are not in the CSV)
    for (final m in recs.where((m) => g(m, 'record') == 'meal')) {
      final id = g(m, 'id');
      if (id.isEmpty) continue;
      Meal? meal;
      try {
        meal = Meal.fromJson(
          Map<String, dynamic>.from(jsonDecode(g(m, 'value')) as Map),
        );
      } catch (_) {
        final t = DateTime.tryParse(g(m, 'date'));
        if (t == null) continue;
        meal = Meal(
          id: id,
          time: t,
          type: mealTypeFrom(g(m, 'flag')),
          name: g(m, 'name'),
          kcal: gd(m, 'calories') ?? 0,
          protein: gd(m, 'protein_g') ?? 0,
          fat: gd(m, 'fat_g') ?? 0,
          carbs: gd(m, 'carbs_g') ?? 0,
          source: g(m, 'source').isEmpty ? 'manual' : g(m, 'source'),
        );
      }
      final old = st.meals.where((x) => x.id == meal!.id).firstOrNull;
      // keep the photo of this phone, if it has one
      if (old != null) {
        meal.photo ??= old.photo;
        meal.photoDrive ??= old.photoDrive;
      }
      st.meals.removeWhere((x) => x.id == meal!.id);
      st.meals.add(meal);
      res.meals++;
    }
    st.meals.sort((a, b) => a.time.compareTo(b.time));

    // products the user eats often
    for (final m in recs.where((m) => g(m, 'record') == 'my_food')) {
      try {
        final f = MyFood.fromJson(
          Map<String, dynamic>.from(jsonDecode(g(m, 'value')) as Map),
        );
        st.myFoods.removeWhere((x) => x.id == f.id);
        st.myFoods.add(f);
      } catch (_) {} // an unreadable row is skipped, the rest still imports
    }

    // settings
    final sj = st.settings.toJson();
    for (final m in recs.where((m) => g(m, 'record') == 'setting')) {
      final k = g(m, 'name'), v = g(m, 'value');
      // healthConnect is a per-phone permission, not data
      if (!sj.containsKey(k) ||
          const {
            'activePlanId',
            'healthConnect',
            'onboarded',
            'seenHints',
          }.contains(k)) {
        continue;
      }
      final cur = sj[k];
      if (cur is bool) {
        sj[k] = v.toLowerCase() == 'true' || v == '1';
      } else if (cur is int) {
        sj[k] = int.tryParse(v) ?? cur;
      } else {
        sj[k] = v;
      }
    }
    final active = st.settings.activePlanId;
    st.settings = AppSettings.fromJson(sj)..activePlanId = active;

    st.changed();
    return res;
  }

  static void _ensureExercise(
    AppStore st,
    String id,
    String name,
    ImportResult r, {
    String muscle = '',
  }) {
    if (st.hasExercise(id)) return;
    st.putCustomExercise(
      Exercise(
        id: id,
        name: name.isEmpty ? id : name,
        muscle: muscle.isEmpty ? 'Other' : muscle,
        kind: ExKind.weight,
        custom: true,
      ),
    );
    r.exercises++;
  }
}

class ImportResult {
  final int format;
  int exercises = 0, plans = 0, sessions = 0, bodyWeights = 0, meals = 0;
  ImportResult(this.format);

  @override
  String toString() =>
      '$sessions workouts, $plans plans, $bodyWeights weigh-ins, $meals meals, $exercises custom exercises';
}
