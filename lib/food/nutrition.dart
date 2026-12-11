import '../models.dart';
import '../store.dart';
import 'meal.dart';

/// kcal in 1 kg of body weight change (fat tissue, the usual rule of thumb).
const kcalPerKg = 7700.0;

const activityLevels = {
  'sedentary': (1.2, 'Sedentary', 'Desk job, little walking'),
  'light': (1.375, 'Light', 'Desk job + 1–3 workouts a week'),
  'moderate': (1.55, 'Moderate', '3–5 workouts a week, walks'),
  'active': (1.725, 'Active', 'Hard training 6–7 days a week'),
  'very': (1.9, 'Very active', 'Physical job + training'),
};

double activityFactor(String a) => activityLevels[a]?.$1 ?? 1.375;

/// Mifflin-St Jeor resting energy (BMR), kcal/day.
double? mifflinBmr({
  required String sex,
  required double? weightKg,
  required int heightCm,
  required int? age,
}) {
  if (weightKg == null || heightCm <= 0 || age == null || age <= 0) {
    return null;
  }
  final base = 10 * weightKg + 6.25 * heightCm - 5 * age;
  if (sex == 'male') return base + 5;
  if (sex == 'female') return base - 161;
  return null;
}

class Totals {
  double kcal = 0, protein = 0, fat = 0, carbs = 0;
  int meals = 0;
  void add(Meal m) {
    kcal += m.kcal;
    protein += m.protein;
    fat += m.fat;
    carbs += m.carbs;
    meals++;
  }
}

/// How the burned calories of a day were worked out.
enum BurnSource { watch, estimate, none }

class DayBalance {
  final DateTime date;
  final Totals eaten;
  final double? bmr;
  final int? activeKcal;
  final int? steps;
  final double? burned;
  final BurnSource source;
  final bool complete; // the day is over

  DayBalance({
    required this.date,
    required this.eaten,
    required this.bmr,
    required this.activeKcal,
    required this.steps,
    required this.burned,
    required this.source,
    required this.complete,
  });

  double? get balance => burned == null ? null : eaten.kcal - burned!;
}

class Forecast {
  /// Average daily balance of the last complete days with food logged.
  final double? avgBalance;
  final int days;

  /// kg per week from the calories (negative = losing).
  final double? kgPerWeekCalories;

  /// kg per week from the scale (linear trend of the body weight).
  final double? kgPerWeekScale;
  final int weighIns;

  Forecast({
    this.avgBalance,
    this.days = 0,
    this.kgPerWeekCalories,
    this.kgPerWeekScale,
    this.weighIns = 0,
  });
}

/// All nutrition maths in one place (pure, reads the store).
class Nutrition {
  Nutrition(this.st, {DateTime? now}) : now = now ?? DateTime.now();
  final AppStore st;
  final DateTime now;

  AppSettings get s => st.settings;

  int? get age => s.birthYear > 0 ? now.year - s.birthYear : null;

  /// Body weight to use for [day]: average of the last 7 days of weigh-ins
  /// up to that day, or the latest one before it.
  double? weightOn(DateTime day) {
    final d = dateOnly(day);
    final from = d.subtract(const Duration(days: 6));
    double sum = 0;
    var n = 0;
    double? last;
    for (final e in st.bodyWeights) {
      if (e.date.isAfter(d)) break;
      last = e.kg;
      if (!e.date.isBefore(from)) {
        sum += e.kg;
        n++;
      }
    }
    return n > 0 ? sum / n : last;
  }

  bool get profileComplete =>
      (s.sex == 'male' || s.sex == 'female') &&
      s.birthYear > 1900 &&
      s.heightCm > 0;

  double? bmrOn(DateTime day) {
    final f = mifflinBmr(
      sex: s.sex,
      weightKg: weightOn(day),
      heightCm: s.heightCm,
      age: age,
    );
    if (f != null) return f;
    final e = st.dayEnergy[dateKey(day)];
    return e?.bmrKcal?.toDouble();
  }

  Totals eatenOn(DateTime day) {
    final t = Totals();
    for (final m in st.mealsOn(day)) {
      t.add(m);
    }
    return t;
  }

  DayBalance day(DateTime day) {
    final d = dateOnly(day);
    final complete = d.isBefore(dateOnly(now));
    final bmr = bmrOn(d);
    final e = st.settings.healthConnect ? st.dayEnergy[dateKey(d)] : null;
    double? burned;
    var src = BurnSource.none;
    if (e?.activeKcal != null && bmr != null) {
      // watch: resting energy + what the watch measured on top
      burned = bmr + e!.activeKcal!;
      src = BurnSource.watch;
    } else if (complete && e?.totalKcal != null && e!.totalKcal! > 800) {
      burned = e.totalKcal!.toDouble();
      src = BurnSource.watch;
    } else if (bmr != null) {
      burned = bmr * activityFactor(s.activity);
      src = BurnSource.estimate;
    }
    return DayBalance(
      date: d,
      eaten: eatenOn(d),
      bmr: bmr,
      activeKcal: e?.activeKcal,
      steps: e?.steps,
      burned: burned,
      source: src,
      complete: complete,
    );
  }

  /// Expected calories burned in a whole day: the average of the last 7
  /// complete days measured by the watch, or BMR × activity.
  double? expectedBurn() {
    final today = dateOnly(now);
    final watchDays = <double>[];
    for (var i = 1; i <= 7; i++) {
      final b = day(today.subtract(Duration(days: i)));
      if (b.source == BurnSource.watch && b.burned != null) {
        watchDays.add(b.burned!);
      }
    }
    if (watchDays.length >= 3) {
      return watchDays.reduce((a, b) => a + b) / watchDays.length;
    }
    final bmr = bmrOn(today);
    return bmr == null ? null : bmr * activityFactor(s.activity);
  }

  /// Planned daily surplus (+) or deficit (−) for the goal.
  double get goalDelta {
    final perDay = s.goalRateG / 1000 * kcalPerKg / 7;
    return switch (s.goal) {
      'cut' => -perDay,
      'bulk' => perDay,
      _ => 0,
    };
  }

  /// Daily calorie target.
  double? target() {
    if (s.kcalTarget > 0) return s.kcalTarget.toDouble();
    final e = expectedBurn();
    return e == null ? null : e + goalDelta;
  }

  /// Protein target: 2 g per kg of body weight for strength training.
  double? proteinTarget() {
    final w = weightOn(now);
    return w == null ? null : 2.0 * w;
  }

  Forecast forecast({int days = 7}) {
    final today = dateOnly(now);
    final bal = <double>[];
    for (var i = 1; i <= 14 && bal.length < days; i++) {
      final b = day(today.subtract(Duration(days: i)));
      if (b.eaten.meals >= 2 && b.balance != null) bal.add(b.balance!);
    }
    final avg = bal.isEmpty ? null : bal.reduce((a, b) => a + b) / bal.length;

    // scale: least squares over the last 21 days
    final from = today.subtract(const Duration(days: 21));
    final pts = st.bodyWeights.where((e) => !e.date.isBefore(from)).toList();
    double? slope;
    if (pts.length >= 3 &&
        pts.last.date.difference(pts.first.date).inDays >= 6) {
      final xs = pts
          .map((e) => e.date.difference(from).inHours / 24.0)
          .toList();
      final ys = pts.map((e) => e.kg).toList();
      final mx = xs.reduce((a, b) => a + b) / xs.length;
      final my = ys.reduce((a, b) => a + b) / ys.length;
      double num = 0, den = 0;
      for (var i = 0; i < xs.length; i++) {
        num += (xs[i] - mx) * (ys[i] - my);
        den += (xs[i] - mx) * (xs[i] - mx);
      }
      if (den > 0) slope = num / den * 7;
    }
    return Forecast(
      avgBalance: avg,
      days: bal.length,
      kgPerWeekCalories: avg == null ? null : avg * 7 / kcalPerKg,
      kgPerWeekScale: slope,
      weighIns: pts.length,
    );
  }
}
