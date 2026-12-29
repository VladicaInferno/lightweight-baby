import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../onboarding/hints.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'plans.dart';
import 'workout.dart';
import '../l10n.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final plan = st.activePlan;
    final active = st.active;
    final last = st.sessions.isEmpty ? null : st.sessions.last;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
                child: Row(
                  children: [
                    Image.asset('assets/logo_mark.png', width: 40, height: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'LIGHTWEIGHT ',
                              style: disp(30, spacing: 2),
                            ),
                            TextSpan(
                              text: 'BABY!',
                              style: disp(30, color: C.red, spacing: 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Plans'),
                      icon: const Icon(Icons.view_list_rounded),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PlansScreen()),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              sliver: SliverList.list(
                children: [
                  HintCard(
                    id: Hints.train,
                    icon: Icons.play_circle_outline,
                    title: tr('Train'),
                    text: tr(
                      'Tap START WORKOUT to begin the next day of your plan. Days go in order A → B → C and repeat. The list icon at the top opens your plans.',
                    ),
                  ),
                  if (active != null) _ResumeCard(active),
                  if (plan == null)
                    _EmptyPlan()
                  else if (plan.days.isEmpty)
                    _EmptyPlan(plan: plan)
                  else ...[
                    _NextWorkoutCard(plan: plan, disabled: active != null),
                    const SizedBox(height: 6),
                    SectionTitle(
                      tr('Day {0} exercises', [Plan.letter(plan.nextDay)]),
                      trailing: Text(
                        '${plan.days[plan.nextDay].items.length}',
                        style: disp(20, color: C.text3),
                      ),
                    ),
                    for (final it in plan.days[plan.nextDay].items)
                      _ExerciseRow(item: it),
                  ],
                  if (last != null) ...[
                    SectionTitle(tr('Last workout')),
                    _LastWorkoutCard(last),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  final Session s;
  const _ResumeCard(this.s);
  @override
  Widget build(BuildContext context) {
    final done = s.entries.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: C.redDim,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openWorkout(context),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.play_circle_fill, color: C.red, size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('WORKOUT IN PROGRESS'),
                        style: disp(22, spacing: 1.5),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr('{0} · {1}/{2} done', [
                          trName(s.dayName),
                          done,
                          s.exerciseOrder.length,
                        ]),
                        style: const TextStyle(color: C.text2),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: C.text2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NextWorkoutCard extends StatelessWidget {
  final Plan plan;
  final bool disabled;
  const _NextWorkoutCard({required this.plan, required this.disabled});

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final day = plan.days[plan.nextDay];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A0402), Color(0xFF0E0E0E)],
        ),
        border: Border.all(color: const Color(0xFF3A0705)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  trName(plan.name).toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: C.text2,
                    fontSize: 12,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                tr('NEXT UP'),
                style: TextStyle(
                  color: C.red,
                  fontSize: 12,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: C.red,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(Plan.letter(plan.nextDay), style: disp(44)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  _title(trName(day.name)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: disp(30, spacing: 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // day chooser (rotation goes A→B→C→A, but you can override)
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: plan.days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final sel = i == plan.nextDay;
                return ChoiceChip(
                  label: Text(tr('Day {0}', [Plan.letter(i)])),
                  selected: sel,
                  showCheckmark: false,
                  onSelected: (_) => st.setNextDay(plan, i),
                  selectedColor: C.red,
                  labelStyle: TextStyle(
                    color: sel ? Colors.white : C.text2,
                    fontWeight: FontWeight.w700,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 60,
            child: FilledButton.icon(
              onPressed: disabled || day.items.isEmpty
                  ? null
                  : () {
                      st.startSession(plan, plan.nextDay);
                      openWorkout(context);
                    },
              icon: const Icon(Icons.play_arrow_rounded, size: 30),
              label: Text(tr('START WORKOUT'), style: disp(26, spacing: 2)),
            ),
          ),
        ],
      ),
    );
  }

  static String _title(String name) {
    // "Day A — Power & Density" -> "Power & Density"
    final m = RegExp(r'^day\s+\w+\s*[—\-:]\s*', caseSensitive: false);
    final t = name.replaceFirst(m, '');
    return (t.isEmpty ? name : t).toUpperCase();
  }
}

class _ExerciseRow extends StatelessWidget {
  final PlanItem item;
  const _ExerciseRow({required this.item});
  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final ex = st.exercise(item.exerciseId);
    final last = st.lastResult(ex.id);
    final res = last != null
        ? describeResult(ex.kind, last.$1.weight, last.$1.reps, last.$1.seconds)
        : describeResult(ex.kind, item.weight, item.reps, item.seconds);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            ExThumb(ex, size: 50),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exName(ex),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    tr('{0} · {1} sets', [tr(ex.muscle), item.sets]),
                    style: const TextStyle(color: C.text3, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(res, style: disp(20)),
                Text(
                  last != null ? tr('last') : tr('plan'),
                  style: const TextStyle(color: C.text3, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LastWorkoutCard extends StatelessWidget {
  final Session s;
  const _LastWorkoutCard(this.s);
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trName(s.dayName),
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            df('EEEE, d MMM').format(s.start),
            style: const TextStyle(color: C.text2),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _mini(
                  tr('Time'),
                  s.durationMin == null ? '–' : '${s.durationMin}',
                  tr('min'),
                ),
              ),
              Expanded(
                child: _mini(
                  tr('Burned'),
                  s.calories == null ? '–' : '${s.kcalApprox}${s.calories}',
                  tr('kcal'),
                ),
              ),
              Expanded(
                child: s.fromWatch
                    ? _mini(
                        tr('Avg HR'),
                        s.avgHr == null ? '–' : '${s.avgHr}',
                        tr('bpm'),
                      )
                    : _mini(
                        tr('Volume'),
                        (s.volume / 1000).toStringAsFixed(1),
                        't',
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mini(String l, String v, String u) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        l.toUpperCase(),
        style: const TextStyle(
          color: C.text3,
          fontSize: 11,
          letterSpacing: 1.2,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 4),
      Text.rich(
        TextSpan(
          children: [
            TextSpan(text: v, style: disp(26)),
            TextSpan(
              text: ' $u',
              style: const TextStyle(color: C.text2, fontSize: 12),
            ),
          ],
        ),
      ),
    ],
  );
}

class _EmptyPlan extends StatelessWidget {
  final Plan? plan;
  const _EmptyPlan({this.plan});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: C.card,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      children: [
        const Icon(Icons.event_note, color: C.red, size: 48),
        const SizedBox(height: 10),
        Text(
          plan == null ? 'NO PLAN YET' : tr('PLAN HAS NO DAYS'),
          style: disp(28),
        ),
        const SizedBox(height: 6),
        Text(
          tr('Create a plan with training days and exercises.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: C.text2),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PlansScreen()),
          ),
          child: Text(tr('Open plans')),
        ),
      ],
    ),
  );
}

void openWorkout(BuildContext context) {
  Navigator.of(context).push(
    PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, _, _) => const WorkoutScreen(),
      transitionsBuilder: (_, a, _, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: c,
          child: ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.0).animate(c),
            child: child,
          ),
        );
      },
    ),
  );
}
