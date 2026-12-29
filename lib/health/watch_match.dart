import '../food/nutrition.dart' show mifflinBmr;
import '../models.dart';
import '../store.dart';

/// Readable name of the app (package) that wrote health data.
String appLabel(String source) => switch (source) {
  'com.mi.health' || 'com.xiaomi.wearable' => 'Mi Fitness',
  'com.google.android.apps.fitness' => 'Google Fit',
  'com.samsung.android.app.health' ||
  'com.sec.android.app.shealth' => 'Samsung Health',
  'com.huawei.health' => 'Huawei Health',
  'com.garmin.android.apps.connectmobile' => 'Garmin Connect',
  'com.google.android.apps.healthdata' => 'Health Connect',
  '' => 'Watch',
  _ => source,
};

/// One workout recorded by a watch app (via Health Connect).
class WatchWorkout {
  final String id;
  final DateTime start;
  final DateTime end;
  final String type; // Health Connect exercise type, e.g. STRENGTH_TRAINING
  final String source; // package of the app that wrote it
  final int? activeKcal;
  final int? totalKcal;
  final int? avgHr;
  final int? maxHr;

  const WatchWorkout({
    required this.id,
    required this.start,
    required this.end,
    this.type = 'OTHER',
    this.source = '',
    this.activeKcal,
    this.totalKcal,
    this.avgHr,
    this.maxHr,
  });

  int get durationMin => (end.difference(start).inSeconds / 60).round();

  factory WatchWorkout.fromJson(Map<String, dynamic> j) => WatchWorkout(
    id: j['id'],
    start: DateTime.parse(j['start']),
    end: DateTime.parse(j['end']),
    type: j['type'] ?? 'OTHER',
    source: j['source'] ?? '',
    activeKcal: (j['active'] as num?)?.round(),
    totalKcal: (j['total'] as num?)?.round(),
    avgHr: (j['avgHr'] as num?)?.round(),
    maxHr: (j['maxHr'] as num?)?.round(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'type': type,
    'source': source,
    'active': activeKcal,
    'total': totalKcal,
    'avgHr': avgHr,
    'maxHr': maxHr,
  };

  bool get isStrength => const {
    'STRENGTH_TRAINING',
    'WEIGHTLIFTING',
    'TRADITIONAL_STRENGTH_TRAINING',
    'FUNCTIONAL_STRENGTH_TRAINING',
    'CALISTHENICS',
    'HIGH_INTENSITY_INTERVAL_TRAINING',
    'CROSS_TRAINING',
    'OTHER',
  }.contains(type);

  String get typeLabel {
    final t = type.toLowerCase().replaceAll('_', ' ');
    return t.isEmpty ? 'Workout' : t[0].toUpperCase() + t.substring(1);
  }

  String get sourceLabel => appLabel(source);

  /// Calories burned to show for this workout: the active kcal (the big
  /// number in Mi Fitness, without what the body burns at rest anyway), else
  /// the total when the watch wrote only that. Null when missing or clearly
  /// not complete yet: Mi Fitness sometimes writes the session long before
  /// (or without) its calories, e.g. 25 kcal for an 85 min workout.
  int? get kcal {
    for (final v in [activeKcal, totalKcal]) {
      if (v != null && v > 0 && plausibleKcal(v, durationMin)) return v;
    }
    return null;
  }
}

/// One calorie record as the watch app wrote it to the health store.
class KcalRecord {
  final DateTime start;
  final DateTime end;
  final double kcal;
  final String source;
  const KcalRecord(this.start, this.end, this.kcal, [this.source = '']);
}

/// Active kcal a person burns per minute of ordinary time around a workout.
const _ambientKcalPerMin = 0.5;

/// Calories of the workout [start]..[end] out of [records].
///
/// Watch apps may write calories in blocks (e.g. per hour) that begin before
/// the workout or end after it. Splitting such a block evenly by time gives
/// too little, because nearly all of it was burned in the workout. So the
/// time outside counts at an ordinary rate and the rest goes to the workout,
/// limited to a believable rate so a long walk before it is not swallowed.
double workoutKcal(DateTime start, DateTime end, Iterable<KcalRecord> records) {
  double inside = 0, insideMin = 0;
  final crossing = <(KcalRecord, double, double)>[]; // record, in, out (min)
  for (final r in records) {
    final span = r.end.difference(r.start).inMilliseconds / 60000;
    if (span <= 0) {
      if (!r.start.isBefore(start) && !r.start.isAfter(end)) inside += r.kcal;
      continue;
    }
    final o = overlap(start, end, r.start, r.end).inMilliseconds / 60000;
    if (o <= 0) continue;
    if (span - o < 0.001) {
      inside += r.kcal;
      insideMin += o;
    } else {
      crossing.add((r, o, span - o));
    }
  }
  final rate = insideMin >= 10 ? inside / insideMin : 8.0;
  var sum = inside;
  for (final (r, o, out) in crossing) {
    final even = r.kcal * o / (o + out);
    final most = rate * 1.25 * o;
    var v = r.kcal - out * _ambientKcalPerMin;
    if (v > most) v = most;
    sum += v > even ? v : even;
  }
  return sum;
}

/// A strength workout burns at least ~2 kcal per minute; less than that over
/// a longer workout means the watch has not synced its calories (yet).
bool plausibleKcal(int kcal, int minutes) =>
    minutes < 15 || kcal >= minutes * 2;

/// Calories estimated from average heart rate (Keytel et al. 2005), for when
/// the watch gives none. Needs sex, age and body weight; null without them.
int? kcalFromHeartRate({
  required int? avgHr,
  required int minutes,
  required String sex,
  required int? age,
  required double? weightKg,
}) {
  if (avgHr == null || avgHr < 60 || minutes <= 0) return null;
  if (age == null || age < 10 || weightKg == null || weightKg < 30) return null;
  final double kjPerMin;
  if (sex == 'male') {
    kjPerMin = -55.0969 + 0.6309 * avgHr + 0.1988 * weightKg + 0.2017 * age;
  } else if (sex == 'female') {
    kjPerMin = -20.4022 + 0.4472 * avgHr - 0.1263 * weightKg + 0.074 * age;
  } else {
    return null;
  }
  if (kjPerMin <= 0) return null;
  return (kjPerMin / 4.184 * minutes).round();
}

/// Heart-rate estimate from the user's profile, or null. The formula gives
/// all energy spent, so what the body burns at rest in that time is taken
/// off: the result is comparable to the watch's active calories.
int? estimateKcal(AppStore st, int? avgHr, int minutes) {
  final set = st.settings;
  final w = st.bodyWeights.isEmpty ? null : st.bodyWeights.last.kg;
  final age = set.birthYear > 0 ? DateTime.now().year - set.birthYear : null;
  final gross = kcalFromHeartRate(
    avgHr: avgHr,
    minutes: minutes,
    sex: set.sex,
    age: age,
    weightKg: w,
  );
  if (gross == null) return null;
  final bmr =
      mifflinBmr(sex: set.sex, weightKg: w, heightCm: set.heightCm, age: age) ??
      w! * 24; // ~1 kcal per kg and hour
  final net = (gross - bmr / 1440 * minutes).round();
  return net > 0 ? net : null;
}

Duration overlap(
  DateTime aStart,
  DateTime aEnd,
  DateTime bStart,
  DateTime bEnd,
) {
  final s = aStart.isAfter(bStart) ? aStart : bStart;
  final e = aEnd.isBefore(bEnd) ? aEnd : bEnd;
  return e.isAfter(s) ? e.difference(s) : Duration.zero;
}

/// Overlap counts as "the same workout" when it is at least 10 minutes or
/// 30 % of the shorter of the two.
bool sameWorkout(Session s, WatchWorkout w) {
  final o = overlap(s.start, s.endOrEstimate, w.start, w.end);
  if (o <= Duration.zero) return false;
  final a = s.endOrEstimate.difference(s.start);
  final b = w.end.difference(w.start);
  final shorter = a < b ? a : b;
  return o >= const Duration(minutes: 10) ||
      o.inSeconds >= shorter.inSeconds * 0.3;
}

/// Copies the watch numbers into [s]. With [fillOnly], fields that already
/// have a value are kept (used when re-syncing an already linked workout,
/// so hand edits survive). Calories are the exception: unless they were
/// typed by hand, a later, complete watch value replaces what was there
/// (an incomplete early sync or a heart-rate estimate).
void applyWatch(Session s, WatchWorkout w, {bool fillOnly = false}) {
  s.watchId = w.id;
  s.watchSource = w.source;
  int? pick(int? cur, int? v) => fillOnly ? (cur ?? v) : (v ?? cur);
  s.durationMin = pick(s.durationMin, w.durationMin > 0 ? w.durationMin : null);
  s.totalKcal = w.totalKcal ?? s.totalKcal;
  s.avgHr = pick(s.avgHr, w.avgHr);
  s.maxHr = pick(s.maxHr, w.maxHr);
  final k = w.kcal;
  if (k != null && s.kcalSrc != KcalSrc.manual) {
    s.calories = k;
    s.kcalSrc = KcalSrc.watch;
  } else if (s.kcalSrc == KcalSrc.hr ||
      (s.calories == null && s.kcalSrc != KcalSrc.manual)) {
    // no usable watch calories (yet): estimate from heart rate
    final mins = s.durationMin ?? w.durationMin;
    final e = estimateKcal(AppStore.instance, s.avgHr, mins);
    if (e != null) {
      s.calories = e;
      s.kcalSrc = KcalSrc.hr;
    }
  }
}

/// Best watch workout for an app workout (largest overlap), skipping ids in [taken].
WatchWorkout? bestMatch(
  Session s,
  Iterable<WatchWorkout> ws, {
  Set<String> taken = const {},
}) {
  WatchWorkout? best;
  var bestO = Duration.zero;
  for (final w in ws) {
    if (taken.contains(w.id) || !sameWorkout(s, w)) continue;
    final o = overlap(s.start, s.endOrEstimate, w.start, w.end);
    if (o > bestO) {
      best = w;
      bestO = o;
    }
  }
  return best;
}

/// Links app workouts to watch workouts. Returns how many got newly linked.
/// Already linked workouts are refreshed (empty fields filled in), because a
/// watch often syncs heart rate or calories later than the session itself.
int linkWatchWorkouts(AppStore st, List<WatchWorkout> ws) {
  final byId = {for (final w in ws) w.id: w};
  final taken = <String>{
    for (final s in st.sessions)
      if (s.watchId != null) s.watchId!,
  };
  var linked = 0;
  var changed = false;
  for (final s in st.sessions) {
    if (s.watchId != null) {
      final w = byId[s.watchId];
      if (w != null) {
        final before = s.toJson().toString();
        applyWatch(s, w, fillOnly: true);
        if (s.toJson().toString() != before) changed = true;
      }
      continue;
    }
    final w = bestMatch(s, ws, taken: taken);
    if (w == null) continue;
    applyWatch(s, w);
    taken.add(w.id);
    linked++;
    changed = true;
  }
  if (changed) st.changed();
  return linked;
}

/// Watch workouts that no app workout is linked to.
List<WatchWorkout> unlinked(AppStore st, List<WatchWorkout> ws) {
  final taken = {for (final s in st.sessions) s.watchId};
  return ws.where((w) => !taken.contains(w.id)).toList();
}

/// Saves a watch workout as a workout of its own (no sets).
Session importWatchWorkout(AppStore st, WatchWorkout w) {
  final s = Session(
    id: newId('ses'),
    planId: '',
    dayId: '',
    dayName: '${w.typeLabel} (${w.sourceLabel})',
    start: w.start,
    end: w.end,
    finished: true,
    fromWatch: true,
  );
  applyWatch(s, w);
  st.sessions.add(s);
  st.sessions.sort((a, b) => a.start.compareTo(b.start));
  st.changed();
  return s;
}

/// Links [w] to the app workout [s] by hand (replaces any earlier link of
/// either of them).
void linkByHand(AppStore st, Session s, WatchWorkout w) {
  for (final o in st.sessions) {
    if (o.watchId == w.id && o.id != s.id) {
      if (o.fromWatch) {
        st.sessions.remove(o);
      } else {
        o.watchId = null;
        o.watchSource = null;
      }
      break;
    }
  }
  applyWatch(s, w);
  st.changed();
}
