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
/// so hand edits survive).
void applyWatch(Session s, WatchWorkout w, {bool fillOnly = false}) {
  s.watchId = w.id;
  s.watchSource = w.source;
  int? pick(int? cur, int? v) => fillOnly ? (cur ?? v) : (v ?? cur);
  s.durationMin = pick(s.durationMin, w.durationMin > 0 ? w.durationMin : null);
  s.calories = pick(s.calories, w.activeKcal);
  s.totalKcal = pick(s.totalKcal, w.totalKcal);
  s.avgHr = pick(s.avgHr, w.avgHr);
  s.maxHr = pick(s.maxHr, w.maxHr);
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
