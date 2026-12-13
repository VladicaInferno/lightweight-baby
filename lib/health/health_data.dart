import '../models.dart';

/// Everything else the phone's health store knows about a day, kept so it can
/// be written to Google Drive for weekly analysis (and shown on the Body tab).
/// Values are null when no app wrote that kind of data.
class HealthDay {
  final DateTime date;

  /// Metric name → value. Keys are listed in [HealthDay.columns].
  final Map<String, double> v;
  String sources;

  HealthDay({required this.date, Map<String, double>? v, this.sources = ''})
    : v = v ?? {};

  /// Column name, unit and meaning, in the order of the CSV.
  static const columns = <(String, String)>[
    ('steps', 'steps'),
    ('distance_km', 'walked/run distance, km'),
    ('floors', 'floors climbed'),
    ('active_kcal', 'active calories, kcal'),
    ('total_kcal', 'total calories burned (active + resting), kcal'),
    ('resting_kcal', 'resting (basal) energy, kcal'),
    ('exercise_min', 'minutes of recorded workouts (any type)'),
    ('avg_hr', 'average heart rate of the day, bpm'),
    ('resting_hr', 'resting heart rate, bpm'),
    ('hrv_rmssd_ms', 'heart rate variability (RMSSD), ms'),
    ('spo2_pct', 'blood oxygen saturation, %'),
    ('respiratory_rate', 'breaths per minute'),
    ('sleep_min', 'sleep that ended this morning, minutes asleep'),
    ('weight_kg', 'body weight from a scale/app, kg'),
    ('body_fat_pct', 'body fat, %'),
    ('water_l', 'water drunk, litres'),
    ('hc_food_kcal', 'calories logged in other food apps, kcal'),
    ('hc_protein_g', 'protein logged in other food apps, g'),
    ('hc_fat_g', 'fat logged in other food apps, g'),
    ('hc_carbs_g', 'carbs logged in other food apps, g'),
  ];

  factory HealthDay.fromJson(Map<String, dynamic> j) => HealthDay(
    date: DateTime.parse(j['date']),
    v: {
      for (final e in Map<String, dynamic>.from(j['v'] ?? {}).entries)
        if (e.value is num) e.key: (e.value as num).toDouble(),
    },
    sources: j['sources'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'date': dateKey(date),
    'v': v,
    'sources': sources,
  };
}

/// One sleep session (a night or a nap) with its stages in minutes.
class SleepNight {
  final String id;
  final DateTime start;
  final DateTime end;
  final int? deepMin;
  final int? lightMin;
  final int? remMin;
  final int? awakeMin;

  /// Asleep without a known stage (watches without stage tracking).
  final int? asleepMin;
  final String source;

  const SleepNight({
    required this.id,
    required this.start,
    required this.end,
    this.deepMin,
    this.lightMin,
    this.remMin,
    this.awakeMin,
    this.asleepMin,
    this.source = '',
  });

  int get inBedMin => (end.difference(start).inSeconds / 60).round();

  /// Minutes actually asleep: the stages when there are any, else the time in
  /// bed minus the awake time.
  int get sleepMin {
    final st =
        (deepMin ?? 0) + (lightMin ?? 0) + (remMin ?? 0) + (asleepMin ?? 0);
    if (st > 0) return st;
    return inBedMin - (awakeMin ?? 0);
  }

  /// The day this sleep counts for: the date of waking up.
  DateTime get day => dateOnly(end);

  factory SleepNight.fromJson(Map<String, dynamic> j) => SleepNight(
    id: j['id'],
    start: DateTime.parse(j['start']),
    end: DateTime.parse(j['end']),
    deepMin: (j['deep'] as num?)?.round(),
    lightMin: (j['light'] as num?)?.round(),
    remMin: (j['rem'] as num?)?.round(),
    awakeMin: (j['awake'] as num?)?.round(),
    asleepMin: (j['asleep'] as num?)?.round(),
    source: j['source'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'deep': deepMin,
    'light': lightMin,
    'rem': remMin,
    'awake': awakeMin,
    'asleep': asleepMin,
    'source': source,
  };
}

/// A food entry another app (e.g. a calorie counter) wrote to the health
/// store. Kept apart from the app's own meals.
class HcFood {
  final String id;
  final DateTime time;
  final String name;
  final String meal;
  final double? kcal;
  final double? protein;
  final double? fat;
  final double? carbs;
  final String source;

  const HcFood({
    required this.id,
    required this.time,
    this.name = '',
    this.meal = '',
    this.kcal,
    this.protein,
    this.fat,
    this.carbs,
    this.source = '',
  });

  factory HcFood.fromJson(Map<String, dynamic> j) => HcFood(
    id: j['id'],
    time: DateTime.parse(j['time']),
    name: j['name'] ?? '',
    meal: j['meal'] ?? '',
    kcal: (j['kcal'] as num?)?.toDouble(),
    protein: (j['p'] as num?)?.toDouble(),
    fat: (j['f'] as num?)?.toDouble(),
    carbs: (j['c'] as num?)?.toDouble(),
    source: j['source'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'time': time.toIso8601String(),
    'name': name,
    'meal': meal,
    'kcal': kcal,
    'p': protein,
    'f': fat,
    'c': carbs,
    'source': source,
  };
}
