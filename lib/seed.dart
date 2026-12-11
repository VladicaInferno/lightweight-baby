import 'models.dart';

/// A full-body A/B/C program, preloaded as an example plan.
/// The weights are the author's own; new users get the plan without them
/// (see [buildSeedPlan]) so the first workout starts from their own numbers.
/// Tuple: exerciseId, weight (kg, extra weight for bodyweight moves), reps, sets, seconds.
const _program = <String, List<(String, double?, int?, int, int?)>>{
  'Day A — Power & Density': [
    ('pullup_wide', 25, 8, 4, null),
    ('bench_press', 70, 8, 3, null),
    ('db_press_close', 32, 15, 3, null),
    ('db_upright_row', 22, 10, 3, null),
    ('lateral_raise', 15, 12, 4, null),
    ('biceps_curl_db', 12, 5, 3, null),
    ('skull_crusher', 30, 10, 3, null),
    ('standing_calf', 40, 15, 3, null),
    ('squat', 90, 10, 3, null),
    ('leg_curl', 68, 9, 3, null),
    ('hyperextension', 0, 15, 3, null),
    ('plank', null, null, 1, 60),
  ],
  'Day B — Width & V-Taper': [
    ('lat_pulldown', 72, 8, 3, null),
    ('seated_cable_row', 81, 10, 3, null),
    ('incline_db_press', 26, 12, 3, null),
    ('lateral_raise', 16, 12, 3, null),
    ('reverse_butterfly', 31, 10, 3, null),
    ('db_around', 12, 12, 3, null),
    ('triceps_pushdown', 45, 10, 3, null),
    ('leg_press', 200, 12, 3, null),
    ('romanian_deadlift', 34, 12, 3, null),
    ('leg_raises', 0, 15, 3, null),
  ],
  'Day C — Detail & Volume': [
    ('db_row', 35, 12, 3, null),
    ('incline_bench', 60, 12, 3, null),
    ('butterfly', 31, 8, 3, null),
    ('lateral_raise', 18, 6, 3, null),
    ('cable_front_raise', 30, 10, 3, null),
    ('hammer_curl', 14, 12, 3, null),
    ('overhead_db_ext', 16, 8, 3, null),
    ('leg_extension', 113, 12, 3, null),
    ('db_lunges', 20, 12, 3, null),
    ('hyperextension', 0, 15, 3, null),
    ('body_curl', 0, 15, 3, null),
  ],
};

Plan buildSeedPlan({bool withWeights = false}) {
  final plan = Plan(id: 'plan_fullbody_abc', name: 'Full Body A/B/C');
  var di = 0;
  _program.forEach((dayName, items) {
    final day = PlanDay(id: 'day_seed_$di', name: dayName);
    var ii = 0;
    for (final (ex, w, r, s, sec) in items) {
      day.items.add(
        PlanItem(
          id: 'item_seed_${di}_$ii',
          exerciseId: ex,
          // keep 0 (= no extra weight on bodyweight moves), drop real kg
          weight: withWeights || w == 0 ? w : null,
          reps: r,
          sets: s,
          seconds: sec,
        ),
      );
      ii++;
    }
    plan.days.add(day);
    di++;
  });
  return plan;
}
