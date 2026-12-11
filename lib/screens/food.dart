import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../food/food_ai.dart';
import '../onboarding/hints.dart';
import '../food/meal.dart';
import '../food/nutrition.dart';
import '../health/health_sync.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'food_setup.dart';
import 'meal_edit.dart';
import '../l10n.dart';

class FoodScreen extends StatefulWidget {
  const FoodScreen({super.key});
  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  DateTime _day = dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    FoodAI.instance.key();
    _refreshEnergy();
  }

  void _refreshEnergy() {
    final hs = HealthSync.instance;
    if (!hs.enabled) return;
    final last = hs.lastEnergySync;
    if (last == null || DateTime.now().difference(last).inMinutes >= 10) {
      hs.syncEnergy();
    }
  }

  bool get _isToday => _day == dateOnly(DateTime.now());

  void _shift(int days) {
    final n = _day.add(Duration(days: days));
    if (n.isAfter(dateOnly(DateTime.now()))) return;
    setState(() => _day = dateOnly(n));
  }

  String _dayLabel() {
    final today = dateOnly(DateTime.now());
    if (_day == today) return tr('TODAY');
    if (_day == today.subtract(const Duration(days: 1))) return tr('YESTERDAY');
    return DateFormat('EEE d MMM').format(_day).toUpperCase();
  }

  /// Time for a meal added on the selected day.
  DateTime _mealTime() {
    final now = DateTime.now();
    if (_isToday) return now;
    return DateTime(_day.year, _day.month, _day.day, 13);
  }

  Future<void> _add(MealInput input) async {
    if (input != MealInput.manual && !FoodAI.instance.hasKeyNotifier.value) {
      final ok = await editApiKey(context);
      if (!ok || !mounted) return;
    }
    await addMeal(context, input, time: _mealTime());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppStore.instance,
        HealthSync.instance,
        FoodAI.instance.hasKeyNotifier,
      ]),
      builder: (context, _) {
        final st = AppStore.instance;
        final n = Nutrition(st);
        final b = n.day(_day);
        final meals = st.mealsOn(_day);
        return Scaffold(
          appBar: AppBar(
            title: Text(tr('FOOD')),
            actions: [
              IconButton(
                tooltip: tr('Profile & goal'),
                icon: const Icon(Icons.person_outline),
                onPressed: () => editNutritionProfile(context),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async {
              await HealthSync.instance.syncEnergy();
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                _dayBar(),
                const SizedBox(height: 10),
                HintCard(
                  id: Hints.food,
                  icon: Icons.photo_camera_outlined,
                  title: tr('Food'),
                  text: tr(
                    'Add a meal with a photo or a short text like "buckwheat 200 g, 2 eggs". Claude estimates calories and macros, you can correct everything. Needs your own Anthropic API key in Settings → Food AI.',
                  ),
                ),
                if (!n.profileComplete) ...[
                  _Banner(
                    icon: Icons.person_add_alt_1_outlined,
                    title: tr('Set up your profile'),
                    text: tr(
                      'Sex, age, height and goal: needed to work out how much you burn and your daily target.',
                    ),
                    onTap: () => editNutritionProfile(context),
                  ),
                  const SizedBox(height: 10),
                ],
                _SummaryCard(n: n, b: b, isToday: _isToday),
                const SizedBox(height: 12),
                _addButtons(),
                if (!FoodAI.instance.hasKeyNotifier.value) ...[
                  const SizedBox(height: 10),
                  _Banner(
                    icon: Icons.key_outlined,
                    title: tr('Add your Claude API key'),
                    text: tr(
                      'Needed to estimate calories from photos. It stays on this phone.',
                    ),
                    onTap: () => editApiKey(context),
                  ),
                ],
                if (HealthSync.instance.enabled &&
                    HealthSync.instance.energyPermMissing) ...[
                  const SizedBox(height: 10),
                  _Banner(
                    icon: Icons.favorite_border,
                    title: tr('Allow steps & resting calories'),
                    text: tr(
                      '{0} needs two more permissions for the daily balance.',
                      [HealthSync.healthName],
                    ),
                    onTap: () async {
                      final err = await HealthSync.instance.connect();
                      if (context.mounted && err != null) toast(context, err);
                    },
                  ),
                ],
                for (final t in MealType.values)
                  ..._mealGroup(t, meals.where((m) => m.type == t).toList()),
                if (meals.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        tr('No meals logged this day'),
                        style: TextStyle(color: C.text3),
                      ),
                    ),
                  ),
                SectionTitle(tr('Forecast')),
                _ForecastCard(n: n),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _dayBar() => Row(
    children: [
      IconButton(
        icon: const Icon(Icons.chevron_left),
        onPressed: () => _shift(-1),
      ),
      Expanded(
        child: GestureDetector(
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _day,
              firstDate: DateTime(2024),
              lastDate: DateTime.now(),
            );
            if (d != null) setState(() => _day = dateOnly(d));
          },
          child: Text(
            _dayLabel(),
            textAlign: TextAlign.center,
            style: disp(24, spacing: 2),
          ),
        ),
      ),
      IconButton(
        icon: Icon(Icons.chevron_right, color: _isToday ? C.line : null),
        onPressed: _isToday ? null : () => _shift(1),
      ),
    ],
  );

  Widget _addButtons() => Row(
    children: [
      Expanded(
        flex: 3,
        child: FilledButton.icon(
          onPressed: () => _add(MealInput.camera),
          icon: const Icon(Icons.photo_camera),
          label: Text(tr('PHOTO')),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 2,
        child: OutlinedButton(
          onPressed: () => _add(MealInput.gallery),
          child: const Icon(Icons.photo_library_outlined),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        flex: 2,
        child: OutlinedButton(
          onPressed: () => _add(MealInput.text),
          child: const Icon(Icons.edit_note),
        ),
      ),
    ],
  );

  List<Widget> _mealGroup(MealType t, List<Meal> list) {
    if (list.isEmpty) return const [];
    final kcal = list.fold<double>(0, (a, m) => a + m.kcal);
    return [
      SectionTitle(
        mealLabel(t),
        trailing: Text(
          '${kcal.round()} ${tr('kcal')}',
          style: const TextStyle(color: C.text2, fontWeight: FontWeight.w600),
        ),
      ),
      for (final m in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _MealTile(meal: m),
        ),
    ];
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.title,
    required this.text,
    required this.onTap,
  });
  final IconData icon;
  final String title, text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: C.redDim,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      leading: Icon(icon, color: C.text),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(text, style: const TextStyle(color: C.text2)),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.n, required this.b, required this.isToday});
  final Nutrition n;
  final DayBalance b;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final target = n.target();
    final eaten = b.eaten.kcal;
    final ratio = target == null || target <= 0
        ? 0.0
        : (eaten / target).clamp(0.0, 1.0);
    final over = target != null && eaten > target;
    final left = target == null ? null : target - eaten;
    final pTarget = n.proteinTarget();

    String burnedLine;
    if (b.burned == null) {
      burnedLine = tr('Fill in your profile to see calories burned');
    } else if (b.source == BurnSource.watch && b.activeKcal != null) {
      burnedLine =
          tr('Resting {0} + active {1} (watch)', [
            b.bmr!.round(),
            b.activeKcal,
          ]) +
          '${b.steps != null ? ' · ${NumberFormat.decimalPattern().format(b.steps)} ${tr('steps')}' : ''}';
    } else if (b.source == BurnSource.watch) {
      burnedLine = tr('Total from the watch');
    } else {
      burnedLine =
          tr('Resting {0} × {1} activity (estimate)', [
            b.bmr!.round(),
            activityFactor(n.s.activity),
          ]) +
          '${b.steps != null ? ' · ${NumberFormat.decimalPattern().format(b.steps)} ${tr('steps')}' : ''}';
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(eaten.round().toString(), style: disp(56)),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  target == null
                      ? tr('kcal eaten')
                      : '/ ${target.round()} ${tr('kcal')}',
                  style: const TextStyle(color: C.text2, fontSize: 15),
                ),
              ),
              const Spacer(),
              if (left != null && isToday)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      left.abs().round().toString(),
                      style: disp(30, color: over ? C.redHi : C.green),
                    ),
                    Text(
                      over ? 'OVER' : tr('LEFT'),
                      style: const TextStyle(
                        color: C.text3,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: C.line,
              color: over ? C.redHi : C.red,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _Macro(
                tr('Protein'),
                b.eaten.protein,
                target: pTarget,
                color: C.red,
              ),
              _Macro(tr('Fat'), b.eaten.fat),
              _Macro(tr('Carbs'), b.eaten.carbs),
            ],
          ),
          const Divider(height: 28),
          Row(
            children: [
              Expanded(
                child: _kv(
                  b.complete ? 'BURNED' : tr('BURNED (DAY)'),
                  b.burned == null ? '–' : b.burned!.round().toString(),
                ),
              ),
              Expanded(
                child: _kv(
                  tr('BALANCE'),
                  b.balance == null
                      ? '–'
                      : '${b.balance! > 0 ? '+' : ''}${b.balance!.round()}',
                  color: b.balance == null
                      ? null
                      : (b.balance! < 0 ? C.green : C.redHi),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            burnedLine,
            style: const TextStyle(color: C.text3, fontSize: 12),
          ),
          if (!b.complete && b.source == BurnSource.watch)
            Text(
              tr('Active calories so far today; the day is not over yet.'),
              style: TextStyle(color: C.text3, fontSize: 12),
            ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v, {Color? color}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        k,
        style: const TextStyle(
          color: C.text3,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      const SizedBox(height: 4),
      Text(v, style: disp(28, color: color ?? C.text)),
    ],
  );
}

class _Macro extends StatelessWidget {
  const _Macro(this.label, this.grams, {this.target, this.color});
  final String label;
  final double grams;
  final double? target;
  final Color? color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: C.text3,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: grams.round().toString(),
                style: disp(26, color: color ?? C.text),
              ),
              TextSpan(
                text: target == null
                    ? ' ${tr('g')}'
                    : ' / ${target!.round()} ${tr('g')}',
                style: const TextStyle(color: C.text2, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _MealTile extends StatelessWidget {
  const _MealTile({required this.meal});
  final Meal meal;

  @override
  Widget build(BuildContext context) {
    final m = meal;
    return Material(
      color: C.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => editMeal(context, m),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              MealThumb(meal: m, size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.name.isEmpty ? mealLabel(m.type) : m.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${DateFormat('HH:mm').format(m.time)} · ' +
                          tr('P {0} · F {1} · C {2}', [
                            m.protein.round(),
                            m.fat.round(),
                            m.carbs.round(),
                          ]),
                      style: const TextStyle(color: C.text3, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(m.kcal.round().toString(), style: disp(28)),
                  Text(
                    tr('KCAL'),
                    style: TextStyle(
                      color: C.text3,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Square photo of a meal (or an icon when it has none).
class MealThumb extends StatelessWidget {
  const MealThumb({super.key, required this.meal, this.size = 64});
  final Meal meal;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget icon() => Container(
      width: size,
      height: size,
      color: C.cardHi,
      child: Icon(
        meal.source == 'manual' ? Icons.restaurant : Icons.edit_note,
        color: C.text3,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: meal.photo == null
          ? icon()
          : FutureBuilder<File?>(
              future: AppStore.instance.photoFile(meal),
              builder: (context, snap) => snap.data == null
                  ? icon()
                  : Image.file(
                      snap.data!,
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      cacheWidth: (size * 3).round(),
                    ),
            ),
    );
  }
}

class _ForecastCard extends StatelessWidget {
  const _ForecastCard({required this.n});
  final Nutrition n;

  String _kg(double v) =>
      '${v > 0 ? '+' : ''}${v.toStringAsFixed(2)} ${tr('kg/wk')}';

  @override
  Widget build(BuildContext context) {
    final f = n.forecast();
    final s = n.s;
    final goal = switch (s.goal) {
      'cut' => tr('Cut −{0} kg/wk', [(s.goalRateG / 1000).toStringAsFixed(2)]),
      'bulk' => tr('Bulk +{0} kg/wk', [
        (s.goalRateG / 1000).toStringAsFixed(2),
      ]),
      _ => tr('Maintain weight'),
    };
    final w = n.weightOn(DateTime.now());
    String? in4;
    final rate = f.kgPerWeekCalories ?? f.kgPerWeekScale;
    if (w != null && rate != null) {
      in4 = tr('{0} kg in 4 weeks at this pace', [
        (w + rate * 4).toStringAsFixed(1),
      ]);
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.flag_outlined, size: 18, color: C.text2),
              const SizedBox(width: 8),
              Text(goal, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _stat(
                  tr('BY CALORIES'),
                  f.kgPerWeekCalories == null ? '–' : _kg(f.kgPerWeekCalories!),
                  f.days == 0
                      ? tr('Log 2+ meals a day')
                      : tr('avg {0} kcal/day, {1} d', [
                          '${f.avgBalance! > 0 ? '+' : ''}${f.avgBalance!.round()}',
                          f.days,
                        ]),
                ),
              ),
              Expanded(
                child: _stat(
                  tr('BY SCALE'),
                  f.kgPerWeekScale == null ? '–' : _kg(f.kgPerWeekScale!),
                  f.kgPerWeekScale == null
                      ? tr('Weigh in 3+ times / week')
                      : tr('{0} weigh-ins, 3 weeks', [f.weighIns]),
                ),
              ),
            ],
          ),
          if (in4 != null) ...[
            const SizedBox(height: 12),
            Text(in4, style: const TextStyle(color: C.text2)),
          ],
          if (f.kgPerWeekCalories != null && f.kgPerWeekScale != null) ...[
            const SizedBox(height: 6),
            Text(
              _verdict(f.kgPerWeekCalories!, f.kgPerWeekScale!),
              style: const TextStyle(color: C.text3, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  String _verdict(double cal, double scale) {
    final diff = scale - cal;
    if (diff.abs() < 0.2) {
      return tr('The scale agrees with your food log.');
    }
    if (diff > 0) {
      return tr(
        'The scale goes up faster than the log says: probably some meals or oil are not logged.',
      );
    }
    return tr(
      'You lose faster than the log says: portions may be estimated too high (or water weight).',
    );
  }

  Widget _stat(String k, String v, String sub) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        k,
        style: const TextStyle(
          color: C.text3,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
      const SizedBox(height: 4),
      Text(v, style: disp(24)),
      const SizedBox(height: 2),
      Text(sub, style: const TextStyle(color: C.text3, fontSize: 11)),
    ],
  );
}
