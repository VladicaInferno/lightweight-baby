import 'dart:math';

/// How an exercise is measured.
enum ExKind { weight, bodyweight, time }

ExKind exKindFrom(String? s) =>
    ExKind.values.firstWhere((k) => k.name == s, orElse: () => ExKind.weight);

final _rnd = Random();
String newId(String prefix) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rnd.nextInt(1 << 20).toRadixString(36)}';

double? _d(dynamic v) => v == null ? null : (v as num).toDouble();
int? _i(dynamic v) => v == null ? null : (v as num).round();

const muscleGroups = [
  'Chest',
  'Back',
  'Shoulders',
  'Biceps',
  'Triceps',
  'Legs',
  'Glutes',
  'Calves',
  'Core',
  'Traps',
  'Forearms',
  'Other',
];

class Exercise {
  final String id;
  String name;
  String muscle;
  ExKind kind;
  final List<String> images;
  final List<String> instructions;
  final String equipment;
  final bool custom;

  /// Strength lifts where adding weight is how you progress (barbell,
  /// dumbbell, machine, cable). Not abs / core work, forearm finishers or
  /// loaded carries: those get no "Lightweight!" prompt.
  bool get progressesByWeight =>
      kind == ExKind.weight &&
      muscle != 'Core' &&
      muscle != 'Forearms' &&
      equipment != 'body only';

  Exercise({
    required this.id,
    required this.name,
    required this.muscle,
    required this.kind,
    this.images = const [],
    this.instructions = const [],
    this.equipment = '',
    this.custom = false,
  });

  factory Exercise.fromJson(Map<String, dynamic> j, {bool custom = false}) =>
      Exercise(
        id: j['id'],
        name: j['name'],
        muscle: j['muscle'] ?? 'Other',
        kind: exKindFrom(j['kind']),
        images: List<String>.from(j['images'] ?? const []),
        instructions: List<String>.from(j['instructions'] ?? const []),
        equipment: j['equipment'] ?? '',
        custom: j['custom'] ?? custom,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'muscle': muscle,
    'kind': kind.name,
    'images': images,
    'instructions': instructions,
    'equipment': equipment,
    'custom': custom,
  };
}

class PlanItem {
  final String id;
  String exerciseId;
  int sets;
  double? weight; // starting / target working weight
  int? reps;
  int? seconds;
  String note;

  PlanItem({
    required this.id,
    required this.exerciseId,
    this.sets = 3,
    this.weight,
    this.reps,
    this.seconds,
    this.note = '',
  });

  factory PlanItem.fromJson(Map<String, dynamic> j) => PlanItem(
    id: j['id'],
    exerciseId: j['exerciseId'],
    sets: _i(j['sets']) ?? 3,
    weight: _d(j['weight']),
    reps: _i(j['reps']),
    seconds: _i(j['seconds']),
    note: j['note'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'exerciseId': exerciseId,
    'sets': sets,
    'weight': weight,
    'reps': reps,
    'seconds': seconds,
    'note': note,
  };

  PlanItem copy() => PlanItem.fromJson(toJson());
}

class PlanDay {
  final String id;
  String name;
  List<PlanItem> items;

  PlanDay({required this.id, required this.name, List<PlanItem>? items})
    : items = items ?? [];

  factory PlanDay.fromJson(Map<String, dynamic> j) => PlanDay(
    id: j['id'],
    name: j['name'] ?? '',
    items: (j['items'] as List? ?? [])
        .map((e) => PlanItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class Plan {
  final String id;
  String name;
  List<PlanDay> days;
  int nextDay;

  Plan({
    required this.id,
    required this.name,
    List<PlanDay>? days,
    this.nextDay = 0,
  }) : days = days ?? [];

  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
    id: j['id'],
    name: j['name'] ?? 'Plan',
    nextDay: _i(j['nextDay']) ?? 0,
    days: (j['days'] as List? ?? [])
        .map((e) => PlanDay.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'nextDay': nextDay,
    'days': days.map((e) => e.toJson()).toList(),
  };

  Plan deepCopy() => Plan.fromJson(toJson());

  /// Letter label for a day index: A, B, C ... Z, AA ...
  static String letter(int i) {
    var s = '';
    var n = i;
    do {
      s = String.fromCharCode(65 + n % 26) + s;
      n = n ~/ 26 - 1;
    } while (n >= 0);
    return s;
  }
}

class SetEntry {
  final String id;
  final String exerciseId;
  double? weight;
  int? reps;
  int? seconds;
  bool skipped;
  DateTime time;

  SetEntry({
    required this.id,
    required this.exerciseId,
    this.weight,
    this.reps,
    this.seconds,
    this.skipped = false,
    required this.time,
  });

  factory SetEntry.fromJson(Map<String, dynamic> j) => SetEntry(
    id: j['id'],
    exerciseId: j['exerciseId'],
    weight: _d(j['weight']),
    reps: _i(j['reps']),
    seconds: _i(j['seconds']),
    skipped: j['skipped'] ?? false,
    time: DateTime.parse(j['time']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'exerciseId': exerciseId,
    'weight': weight,
    'reps': reps,
    'seconds': seconds,
    'skipped': skipped,
    'time': time.toIso8601String(),
  };

  /// Epley estimated one-rep max.
  double? get e1rm {
    if (weight == null || reps == null || reps! <= 0) return null;
    if (reps == 1) return weight;
    return weight! * (1 + reps! / 30.0);
  }
}

/// Where a workout's calories came from.
abstract final class KcalSrc {
  static const watch = 'watch';
  static const hr = 'hr'; // estimated from heart rate
  static const manual = 'manual';
}

class Session {
  final String id;
  String planId;
  String dayId;
  String dayName;
  DateTime start;
  DateTime? end;
  int? durationMin;

  /// Calories burned in the workout: the one number shown in the app.
  /// From the watch (its total, else its active kcal), typed by hand, or
  /// estimated from heart rate; see [kcalSrc].
  int? calories;
  int? totalKcal; // raw watch total (active + resting), kept for the export
  String? kcalSrc; // KcalSrc.watch / hr / manual, null = not set
  int? avgHr;
  int? maxHr;
  String? watchId; // Health Connect exercise session id, when linked
  String? watchSource; // app that wrote it, e.g. com.mi.health
  bool fromWatch; // created from a watch workout (no sets logged in the app)
  bool finished;
  int currentIndex;
  List<String> exerciseOrder; // exercise ids for this session
  List<SetEntry> entries;

  Session({
    required this.id,
    required this.planId,
    required this.dayId,
    required this.dayName,
    required this.start,
    this.end,
    this.durationMin,
    this.calories,
    this.totalKcal,
    this.kcalSrc,
    this.avgHr,
    this.maxHr,
    this.watchId,
    this.watchSource,
    this.fromWatch = false,
    this.finished = false,
    this.currentIndex = 0,
    List<String>? exerciseOrder,
    List<SetEntry>? entries,
  }) : exerciseOrder = exerciseOrder ?? [],
       entries = entries ?? [];

  /// Up to v1.5 a workout had two kcal fields, "Active" and "Total". Since
  /// v1.6 [calories] is the one number; old data takes the total when there
  /// is one (it was usually typed from the watch screen).
  factory Session.fromJson(Map<String, dynamic> j) {
    final s = Session._fromJson(j);
    if (!j.containsKey('kcalSrc')) s.migrateKcal();
    return s;
  }

  /// See [Session.fromJson]; also used for CSV backups made before v1.6.
  void migrateKcal() {
    if (totalKcal != null) {
      calories = totalKcal;
      kcalSrc = KcalSrc.manual;
    } else if (calories != null) {
      kcalSrc = watchId != null ? KcalSrc.watch : KcalSrc.manual;
    }
  }

  factory Session._fromJson(Map<String, dynamic> j) => Session(
    id: j['id'],
    planId: j['planId'] ?? '',
    dayId: j['dayId'] ?? '',
    dayName: j['dayName'] ?? '',
    start: DateTime.parse(j['start']),
    end: j['end'] == null ? null : DateTime.parse(j['end']),
    durationMin: _i(j['durationMin']),
    calories: _i(j['calories']),
    totalKcal: _i(j['totalKcal']),
    kcalSrc: j['kcalSrc'],
    avgHr: _i(j['avgHr']),
    maxHr: _i(j['maxHr']),
    watchId: j['watchId'],
    watchSource: j['watchSource'],
    fromWatch: j['fromWatch'] ?? false,
    finished: j['finished'] ?? false,
    currentIndex: _i(j['currentIndex']) ?? 0,
    exerciseOrder: List<String>.from(j['exerciseOrder'] ?? const []),
    entries: (j['entries'] as List? ?? [])
        .map((e) => SetEntry.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'planId': planId,
    'dayId': dayId,
    'dayName': dayName,
    'start': start.toIso8601String(),
    'end': end?.toIso8601String(),
    'durationMin': durationMin,
    'calories': calories,
    'totalKcal': totalKcal,
    'kcalSrc': kcalSrc,
    'avgHr': avgHr,
    'maxHr': maxHr,
    'watchId': watchId,
    'watchSource': watchSource,
    'fromWatch': fromWatch,
    'finished': finished,
    'currentIndex': currentIndex,
    'exerciseOrder': exerciseOrder,
    'entries': entries.map((e) => e.toJson()).toList(),
  };

  SetEntry? entryFor(String exerciseId) {
    for (final e in entries) {
      if (e.exerciseId == exerciseId) return e;
    }
    return null;
  }

  /// End time, or start + duration for workouts saved without one.
  DateTime get endOrEstimate =>
      end ?? start.add(Duration(minutes: durationMin ?? 60));

  /// Total kg lifted (weight × reps) over working sets.
  double get volume => entries.fold(
    0.0,
    (s, e) => s + (e.skipped ? 0 : (e.weight ?? 0) * (e.reps ?? 0)).toDouble(),
  );
}

class BodyWeightEntry {
  final DateTime date; // date only (local)
  double kg;

  BodyWeightEntry({required this.date, required this.kg});

  factory BodyWeightEntry.fromJson(Map<String, dynamic> j) => BodyWeightEntry(
    date: DateTime.parse(j['date']),
    kg: (j['kg'] as num).toDouble(),
  );

  Map<String, dynamic> toJson() => {'date': dateKey(date), 'kg': kg};
}

String dateKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class AppSettings {
  String? activePlanId;
  bool reminderOn;
  int reminderHour;
  int reminderMinute;
  bool showWarmups;
  bool keepScreenOn;
  bool healthConnect;
  // nutrition profile (v1.3)
  String sex; // male | female | '' (not set)
  int birthYear; // 0 = not set
  int heightCm; // 0 = not set
  String activity; // sedentary | light | moderate | active | very
  String goal; // cut | maintain | bulk
  int goalRateG; // planned change, grams per week (always positive)
  int kcalTarget; // 0 = automatic
  String aiModel; // haiku | sonnet
  String language; // en | uk
  // v1.7
  bool musicBar; // player controls on the workout screen (Android)
  String foodNote; // standing note sent to Claude with every estimate
  // first-run welcome and one-time hint cards (v1.4)
  bool onboarded;
  List<String> seenHints;

  AppSettings({
    this.activePlanId,
    this.reminderOn = false,
    this.reminderHour = 10,
    this.reminderMinute = 0,
    this.showWarmups = true,
    this.keepScreenOn = true,
    this.healthConnect = false,
    this.sex = '',
    this.birthYear = 0,
    this.heightCm = 0,
    this.activity = 'light',
    this.goal = 'maintain',
    this.goalRateG = 400,
    this.kcalTarget = 0,
    this.aiModel = 'haiku',
    this.language = 'en',
    this.musicBar = true,
    this.foodNote = '',
    this.onboarded = false,
    List<String>? seenHints,
  }) : seenHints = seenHints ?? [];

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    activePlanId: j['activePlanId'],
    reminderOn: j['reminderOn'] ?? false,
    reminderHour: _i(j['reminderHour']) ?? 10,
    reminderMinute: _i(j['reminderMinute']) ?? 0,
    showWarmups: j['showWarmups'] ?? true,
    keepScreenOn: j['keepScreenOn'] ?? true,
    healthConnect: j['healthConnect'] == true || j['healthConnect'] == 'true',
    sex: j['sex'] ?? '',
    birthYear: _i(j['birthYear']) ?? 0,
    heightCm: _i(j['heightCm']) ?? 0,
    activity: j['activity'] ?? 'light',
    goal: j['goal'] ?? 'maintain',
    goalRateG: _i(j['goalRateG']) ?? 400,
    kcalTarget: _i(j['kcalTarget']) ?? 0,
    aiModel: j['aiModel'] ?? 'haiku',
    language: j['language'] == 'uk' ? 'uk' : 'en',
    musicBar: j['musicBar'] ?? true,
    foodNote: j['foodNote'] ?? '',
    // Data saved before v1.4 has no flag: those users already know the app.
    onboarded: j['onboarded'] ?? j.isNotEmpty,
    seenHints: [for (final h in (j['seenHints'] as List? ?? const [])) '$h'],
  );

  Map<String, dynamic> toJson() => {
    'activePlanId': activePlanId,
    'reminderOn': reminderOn,
    'reminderHour': reminderHour,
    'reminderMinute': reminderMinute,
    'showWarmups': showWarmups,
    'keepScreenOn': keepScreenOn,
    'healthConnect': healthConnect,
    'sex': sex,
    'birthYear': birthYear,
    'heightCm': heightCm,
    'activity': activity,
    'goal': goal,
    'goalRateG': goalRateG,
    'kcalTarget': kcalTarget,
    'aiModel': aiModel,
    'language': language,
    'musicBar': musicBar,
    'foodNote': foodNote,
    'onboarded': onboarded,
    'seenHints': seenHints,
  };
}

/// Formats a weight without trailing ".0": 70 -> "70", 72.5 -> "72.5".
String fmtKg(double? kg) {
  if (kg == null) return '–';
  if (kg == kg.roundToDouble()) return kg.toStringAsFixed(0);
  final s = kg.toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

String fmtSeconds(int s) {
  if (s < 60) return '${s}s';
  final m = s ~/ 60, r = s % 60;
  return r == 0 ? '${m}m' : '${m}m ${r}s';
}
