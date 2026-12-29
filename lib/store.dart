import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import 'food/meal.dart';
import 'food/my_food.dart';
import 'health/health_data.dart';
import 'health/watch_match.dart';
import 'models.dart';
import 'seed.dart';

/// Single source of truth. Everything lives in one JSON file on the device.
class AppStore extends ChangeNotifier {
  AppStore._();
  static final AppStore instance = AppStore._();

  static const dataVersion = 1;

  final Map<String, Exercise> _builtIn = {};
  final Map<String, Exercise> _custom = {};
  List<Plan> plans = [];
  List<Session> sessions = []; // finished sessions, newest last
  Session? active;
  List<BodyWeightEntry> bodyWeights = []; // sorted by date
  AppSettings settings = AppSettings();
  List<Meal> meals = []; // sorted by time
  List<MyFood> myFoods = []; // products the user eats often (v1.7)
  Map<String, DayEnergy> dayEnergy = {}; // by dateKey, from Health Connect
  // More Health Connect data, kept for the Drive export (v1.5).
  Map<String, HealthDay> healthDays = {}; // by dateKey
  Map<String, SleepNight> sleeps = {}; // by id
  Map<String, WatchWorkout> hcWorkouts = {}; // every workout type, by id
  Map<String, HcFood> hcFoods = {}; // food other apps logged, by id

  File? _file;
  Directory? _dir;
  bool loaded = false;

  // ---------------------------------------------------------------- loading

  Future<void> load({Directory? dir, String? libraryJson}) async {
    final lib =
        libraryJson ?? await rootBundle.loadString('assets/exercises.json');
    _builtIn.clear();
    for (final e in (jsonDecode(lib) as List)) {
      final ex = Exercise.fromJson(Map<String, dynamic>.from(e));
      _builtIn[ex.id] = ex;
    }
    final d = dir ?? await getApplicationDocumentsDirectory();
    _dir = d;
    _file = File('${d.path}/lightweight_baby_data.json');
    if (await _file!.exists()) {
      try {
        _fromJson(jsonDecode(await _file!.readAsString()));
      } catch (e) {
        debugPrint('Failed to read data: $e');
        // keep a copy of the unreadable file so nothing is lost
        await _file!.copy('${_file!.path}.broken');
        _seed();
      }
    } else {
      _seed();
      await save();
    }
    loaded = true;
    notifyListeners();
  }

  void _seed() {
    final p = buildSeedPlan();
    plans = [p];
    settings = AppSettings(activePlanId: p.id);
  }

  void _fromJson(Map<String, dynamic> j) {
    _custom.clear();
    for (final e in (j['customExercises'] as List? ?? [])) {
      final ex = Exercise.fromJson(Map<String, dynamic>.from(e), custom: true);
      _custom[ex.id] = ex;
    }
    plans = (j['plans'] as List? ?? [])
        .map((e) => Plan.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    sessions = (j['sessions'] as List? ?? [])
        .map((e) => Session.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    active = j['active'] == null
        ? null
        : Session.fromJson(Map<String, dynamic>.from(j['active']));
    bodyWeights =
        (j['bodyWeights'] as List? ?? [])
            .map((e) => BodyWeightEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));
    settings = AppSettings.fromJson(
      Map<String, dynamic>.from(j['settings'] ?? const {}),
    );
    sessions.sort((a, b) => a.start.compareTo(b.start));
    meals =
        (j['meals'] as List? ?? [])
            .map((e) => Meal.fromJson(Map<String, dynamic>.from(e)))
            .toList()
          ..sort((a, b) => a.time.compareTo(b.time));
    myFoods = [
      for (final e in (j['myFoods'] as List? ?? []))
        MyFood.fromJson(Map<String, dynamic>.from(e)),
    ];
    healthDays = {};
    for (final e in (j['healthDays'] as List? ?? [])) {
      final d = HealthDay.fromJson(Map<String, dynamic>.from(e));
      healthDays[dateKey(d.date)] = d;
    }
    sleeps = {
      for (final e in (j['sleeps'] as List? ?? []))
        e['id'] as String: SleepNight.fromJson(Map<String, dynamic>.from(e)),
    };
    hcWorkouts = {
      for (final e in (j['hcWorkouts'] as List? ?? []))
        e['id'] as String: WatchWorkout.fromJson(Map<String, dynamic>.from(e)),
    };
    hcFoods = {
      for (final e in (j['hcFoods'] as List? ?? []))
        e['id'] as String: HcFood.fromJson(Map<String, dynamic>.from(e)),
    };
    dayEnergy = {};
    for (final e in (j['dayEnergy'] as List? ?? [])) {
      final de = DayEnergy.fromJson(Map<String, dynamic>.from(e));
      dayEnergy[dateKey(de.date)] = de;
    }
  }

  Map<String, dynamic> toJson() => {
    'version': dataVersion,
    'customExercises': _custom.values.map((e) => e.toJson()).toList(),
    'plans': plans.map((e) => e.toJson()).toList(),
    'sessions': sessions.map((e) => e.toJson()).toList(),
    'active': active?.toJson(),
    'bodyWeights': bodyWeights.map((e) => e.toJson()).toList(),
    'settings': settings.toJson(),
    'meals': meals.map((e) => e.toJson()).toList(),
    'myFoods': myFoods.map((e) => e.toJson()).toList(),
    'dayEnergy': dayEnergy.values.map((e) => e.toJson()).toList(),
    'healthDays': healthDays.values.map((e) => e.toJson()).toList(),
    'sleeps': sleeps.values.map((e) => e.toJson()).toList(),
    'hcWorkouts': hcWorkouts.values.map((e) => e.toJson()).toList(),
    'hcFoods': hcFoods.values.map((e) => e.toJson()).toList(),
  };

  Future<void>? _pending;
  bool _dirty = false;

  /// Atomic write: temp file + rename. Coalesces rapid saves.
  Future<void> save() async {
    _dirty = true;
    if (_pending != null) return _pending;
    _pending = () async {
      while (_dirty) {
        _dirty = false;
        final f = _file;
        if (f == null) break;
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(toJson()), flush: true);
        await tmp.rename(f.path);
      }
    }();
    try {
      await _pending;
    } finally {
      _pending = null;
    }
  }

  void changed() {
    notifyListeners();
    save();
  }

  // ------------------------------------------------------------- exercises

  List<Exercise> get exercises {
    final all = [..._builtIn.values, ..._custom.values];
    all.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return all;
  }

  Exercise exercise(String id) =>
      _custom[id] ??
      _builtIn[id] ??
      Exercise(id: id, name: id, muscle: 'Other', kind: ExKind.weight);

  bool hasExercise(String id) =>
      _custom.containsKey(id) || _builtIn.containsKey(id);

  Exercise addCustomExercise(String name, String muscle, ExKind kind) {
    final ex = Exercise(
      id: newId('ex'),
      name: name,
      muscle: muscle,
      kind: kind,
      custom: true,
    );
    _custom[ex.id] = ex;
    changed();
    return ex;
  }

  void putCustomExercise(Exercise ex) {
    _custom[ex.id] = ex;
  }

  Iterable<Exercise> get customExercises => _custom.values;

  void deleteCustomExercise(String id) {
    _custom.remove(id);
    changed();
  }

  // ----------------------------------------------------------------- plans

  Plan? get activePlan {
    for (final p in plans) {
      if (p.id == settings.activePlanId) return p;
    }
    return plans.isEmpty ? null : plans.first;
  }

  Plan? plan(String id) {
    for (final p in plans) {
      if (p.id == id) return p;
    }
    return null;
  }

  void setActivePlan(String id) {
    settings.activePlanId = id;
    changed();
  }

  void upsertPlan(Plan p) {
    final i = plans.indexWhere((e) => e.id == p.id);
    if (i >= 0) {
      plans[i] = p;
    } else {
      plans.add(p);
    }
    if (p.days.isNotEmpty) p.nextDay = p.nextDay.clamp(0, p.days.length - 1);
    settings.activePlanId ??= p.id;
    changed();
  }

  void deletePlan(String id) {
    plans.removeWhere((p) => p.id == id);
    if (settings.activePlanId == id) {
      settings.activePlanId = plans.isEmpty ? null : plans.first.id;
    }
    changed();
  }

  void setNextDay(Plan p, int index) {
    p.nextDay = index;
    changed();
  }

  // -------------------------------------------------------------- sessions

  Session startSession(Plan plan, int dayIndex) {
    final day = plan.days[dayIndex];
    active = Session(
      id: newId('ses'),
      planId: plan.id,
      dayId: day.id,
      dayName: day.name,
      start: DateTime.now(),
      exerciseOrder: day.items.map((e) => e.exerciseId).toList(),
    );
    changed();
    return active!;
  }

  PlanItem? planItemFor(Session s, String exerciseId) {
    final p = plan(s.planId);
    if (p == null) return null;
    for (final d in p.days) {
      if (d.id == s.dayId) {
        for (final it in d.items) {
          if (it.exerciseId == exerciseId) return it;
        }
      }
    }
    return null;
  }

  void recordEntry(Session s, SetEntry e) {
    s.entries.removeWhere((x) => x.exerciseId == e.exerciseId);
    s.entries.add(e);
    changed();
  }

  void finishActive({
    int? durationMin,
    int? calories,
    String? kcalSrc,
    int? totalKcal,
    int? avgHr,
    int? maxHr,
    String? watchId,
    String? watchSource,
  }) {
    final s = active;
    if (s == null) return;
    s.finished = true;
    s.end = DateTime.now();
    s.durationMin = durationMin;
    s.calories = calories;
    s.kcalSrc = calories == null ? null : kcalSrc;
    s.totalKcal = totalKcal;
    s.avgHr = avgHr;
    s.maxHr = maxHr;
    s.watchId = watchId;
    s.watchSource = watchSource;
    sessions.add(s);
    sessions.sort((a, b) => a.start.compareTo(b.start));
    final p = plan(s.planId);
    if (p != null && p.days.isNotEmpty) {
      final di = p.days.indexWhere((d) => d.id == s.dayId);
      if (di >= 0) p.nextDay = (di + 1) % p.days.length;
    }
    active = null;
    changed();
  }

  void discardActive() {
    active = null;
    changed();
  }

  void deleteSession(String id) {
    sessions.removeWhere((s) => s.id == id);
    changed();
  }

  void updateSession(Session s) {
    changed();
  }

  /// Most recent recorded (not skipped) result for an exercise.
  (SetEntry, Session)? lastResult(String exerciseId, {String? excludeId}) {
    for (var i = sessions.length - 1; i >= 0; i--) {
      final s = sessions[i];
      if (s.id == excludeId) continue;
      final e = s.entryFor(exerciseId);
      if (e != null && !e.skipped) return (e, s);
    }
    return null;
  }

  /// All results for an exercise, oldest first.
  List<(SetEntry, Session)> history(String exerciseId) {
    final out = <(SetEntry, Session)>[];
    for (final s in sessions) {
      final e = s.entryFor(exerciseId);
      if (e != null && !e.skipped) out.add((e, s));
    }
    return out;
  }

  /// Personal best by estimated 1RM (or by reps/seconds when no weight).
  SetEntry? best(String exerciseId) {
    SetEntry? b;
    double score(SetEntry e) =>
        e.e1rm ?? (e.seconds?.toDouble() ?? e.reps?.toDouble() ?? 0);
    for (final (e, _) in history(exerciseId)) {
      if (b == null || score(e) > score(b)) b = e;
    }
    return b;
  }

  // ------------------------------------------------------------ bodyweight

  void setBodyWeight(DateTime date, double kg) {
    final d = dateOnly(date);
    final i = bodyWeights.indexWhere((e) => e.date == d);
    if (i >= 0) {
      bodyWeights[i].kg = kg;
    } else {
      bodyWeights.add(BodyWeightEntry(date: d, kg: kg));
      bodyWeights.sort((a, b) => a.date.compareTo(b.date));
    }
    changed();
  }

  void deleteBodyWeight(DateTime date) {
    bodyWeights.removeWhere((e) => e.date == dateOnly(date));
    changed();
  }

  BodyWeightEntry? get todayWeight {
    final t = dateOnly(DateTime.now());
    for (final e in bodyWeights.reversed) {
      if (e.date == t) return e;
    }
    return null;
  }

  // ------------------------------------------------------------------ food

  /// Folder with meal photos (app private storage).
  Future<Directory> photoDir() async {
    final base = _dir ?? await getApplicationDocumentsDirectory();
    final d = Directory('${base.path}/food_photos');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<File?> photoFile(Meal m) async {
    if (m.photo == null) return null;
    final f = File('${(await photoDir()).path}/${m.photo}');
    return await f.exists() ? f : null;
  }

  List<Meal> mealsOn(DateTime day) {
    final d = dateOnly(day);
    return meals.where((m) => dateOnly(m.time) == d).toList();
  }

  void upsertMeal(Meal m) {
    meals.removeWhere((x) => x.id == m.id);
    meals.add(m);
    meals.sort((a, b) => a.time.compareTo(b.time));
    changed();
  }

  Future<void> deleteMeal(String id) async {
    final i = meals.indexWhere((m) => m.id == id);
    if (i < 0) return;
    final m = meals.removeAt(i);
    changed();
    try {
      final f = await photoFile(m);
      await f?.delete();
    } catch (_) {}
  }

  /// Adds [f] or replaces the product with the same id.
  void upsertMyFood(MyFood f) {
    final i = myFoods.indexWhere((x) => x.id == f.id);
    if (i >= 0) {
      myFoods[i] = f;
    } else {
      myFoods.add(f);
    }
    changed();
  }

  void deleteMyFood(String id) {
    myFoods.removeWhere((x) => x.id == id);
    changed();
  }

  void putDayEnergy(List<DayEnergy> list) {
    for (final e in list) {
      dayEnergy[dateKey(e.date)] = e;
    }
    // keep a year
    final cut = DateTime.now().subtract(const Duration(days: 400));
    dayEnergy.removeWhere((_, e) => e.date.isBefore(cut));
    changed();
  }

  // --------------------------------------------------------------- testing

  @visibleForTesting
  void resetForTest() {
    _custom.clear();
    plans = [];
    sessions = [];
    active = null;
    bodyWeights = [];
    settings = AppSettings();
    meals = [];
    myFoods = [];
    dayEnergy = {};
    healthDays = {};
    sleeps = {};
    hcWorkouts = {};
    hcFoods = {};
  }
}
