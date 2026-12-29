import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../onboarding/hints.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'exercise_detail.dart';
import 'library.dart';
import 'watch.dart';
import '../l10n.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('PROGRESS')),
          actions: [
            IconButton(
              tooltip: tr('Exercise library'),
              icon: const Icon(Icons.menu_book_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LibraryScreen()),
              ),
            ),
          ],
          bottom: TabBar(
            indicatorColor: C.red,
            labelColor: C.text,
            unselectedLabelColor: C.text3,
            dividerColor: C.line,
            tabs: [
              Tab(text: tr('Exercises')),
              Tab(text: tr('Workouts')),
            ],
          ),
        ),
        // not const: the tabs must rebuild when the store or language changes
        // ignore: prefer_const_constructors
        body: TabBarView(
          // ignore: prefer_const_constructors
          children: [_ExercisesTab(), _WorkoutsTab()],
        ),
      ),
    );
  }
}

class _ExercisesTab extends StatelessWidget {
  const _ExercisesTab();
  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    // exercises that have history, most recently trained first
    final lastSeen = <String, DateTime>{};
    for (final s in st.sessions) {
      for (final e in s.entries) {
        if (!e.skipped) lastSeen[e.exerciseId] = s.start;
      }
    }
    final ids = lastSeen.keys.toList()
      ..sort((a, b) => lastSeen[b]!.compareTo(lastSeen[a]!));
    // also show exercises of the active plan that have no history yet
    final planIds = <String>[];
    for (final d in st.activePlan?.days ?? const <PlanDay>[]) {
      for (final it in d.items) {
        if (!lastSeen.containsKey(it.exerciseId) &&
            !planIds.contains(it.exerciseId)) {
          planIds.add(it.exerciseId);
        }
      }
    }
    if (ids.isEmpty && planIds.isEmpty) {
      return Center(
        child: Text(
          tr('Finish a workout to see progress.'),
          style: TextStyle(color: C.text2),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        HintCard(
          id: Hints.progress,
          icon: Icons.insights_outlined,
          title: tr('Progress'),
          text: tr(
            'Each exercise shows your best working weight and its trend. Tap one for the full chart and history. The Workouts tab lists every session.',
          ),
        ),
        for (final id in ids) _ExerciseProgressTile(id),
        if (planIds.isNotEmpty) ...[
          SectionTitle(tr('Not logged yet')),
          for (final id in planIds) _ExerciseProgressTile(id),
        ],
      ],
    );
  }
}

class _ExerciseProgressTile extends StatelessWidget {
  final String id;
  const _ExerciseProgressTile(this.id);
  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final ex = st.exercise(id);
    final h = st.history(id);
    String? delta;
    Color dc = C.text3;
    if (h.length >= 2 &&
        h.first.$1.weight != null &&
        h.last.$1.weight != null) {
      final d = h.last.$1.weight! - h.first.$1.weight!;
      if (d.abs() > 0.001) {
        delta = '${d > 0 ? '+' : '−'}${fmtKg(d.abs())} ${tr('kg')}';
        dc = d > 0 ? C.green : C.redHi;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: C.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ExerciseDetailScreen(exerciseId: id),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ExThumb(ex, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        exName(ex),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        h.isEmpty
                            ? tr(ex.muscle)
                            : tr('{0} sessions', [h.length]),
                        style: const TextStyle(color: C.text3, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      h.isEmpty
                          ? '–'
                          : describeResult(
                              ex.kind,
                              h.last.$1.weight,
                              h.last.$1.reps,
                              h.last.$1.seconds,
                            ),
                      style: disp(20),
                    ),
                    if (delta != null)
                      Text(
                        delta,
                        style: TextStyle(
                          color: dc,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right, color: C.text3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkoutsTab extends StatelessWidget {
  const _WorkoutsTab();
  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final list = st.sessions.reversed.toList();
    if (list.isEmpty) {
      return Center(
        child: Text(
          tr('No workouts yet. Go lift!'),
          style: TextStyle(color: C.text2),
        ),
      );
    }
    // simple stats
    final now = DateTime.now();
    final last30 = list
        .where((s) => now.difference(s.start).inDays < 30)
        .length;
    final mins = list.fold<int>(0, (a, s) => a + (s.durationMin ?? 0));
    final kcal = list.fold<int>(0, (a, s) => a + (s.calories ?? 0));
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Row(
          children: [
            Expanded(child: StatTile(tr('Workouts'), '${list.length}')),
            const SizedBox(width: 8),
            Expanded(child: StatTile(tr('Last 30 d'), '$last30')),
            const SizedBox(width: 8),
            Expanded(
              child: StatTile(tr('Hours'), (mins / 60).toStringAsFixed(1)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        StatTile(
          tr('Calories burned (total)'),
          NumberFormat.decimalPattern().format(kcal),
          unit: tr('kcal'),
        ),
        const SizedBox(height: 8),
        for (final s in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: C.card,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SessionDetailScreen(sessionId: s.id),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Column(
                        children: [
                          Text(
                            df('d').format(s.start),
                            style: disp(32, color: C.red),
                          ),
                          Text(
                            df('MMM').format(s.start).toUpperCase(),
                            style: const TextStyle(
                              color: C.text3,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              trName(s.dayName),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                s.fromWatch
                                    ? tr('Watch workout')
                                    : tr('{0} exercises', [
                                        s.entries
                                            .where((e) => !e.skipped)
                                            .length,
                                      ]),
                                if (s.durationMin != null)
                                  '${s.durationMin} ${tr('min')}',
                                if (s.calories != null)
                                  '${s.kcalApprox}${s.calories} ${tr('kcal')}',
                                if (s.avgHr != null) '♥ ${s.avgHr}',
                              ].join(' · '),
                              style: const TextStyle(
                                color: C.text3,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (s.watchId != null)
                        const Padding(
                          padding: EdgeInsets.only(right: 4),
                          child: Icon(Icons.watch, color: C.text3, size: 18),
                        ),
                      const Icon(Icons.chevron_right, color: C.text3),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SessionDetailScreen extends StatelessWidget {
  final String sessionId;
  const SessionDetailScreen({super.key, required this.sessionId});

  Widget _edit(
    BuildContext context,
    Session s,
    String label,
    String unit,
    int? value,
    void Function(int?) set, {
    String prefix = '',
  }) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () async {
      final v = await askNumber(
        context,
        title: label,
        initial: value?.toDouble(),
        unit: unit,
        decimal: false,
      );
      if (v != null) {
        set(v <= 0 ? null : v.round());
        AppStore.instance.updateSession(s);
      }
    },
    child: StatTile(
      '$label ✎',
      value == null ? '–' : '$prefix$value',
      unit: unit,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final s = st.sessions.where((x) => x.id == sessionId).firstOrNull;
        if (s == null) return const Scaffold();
        return Scaffold(
          appBar: AppBar(
            title: Text(df('d MMM yyyy').format(s.start).toUpperCase()),
            actions: [
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final nav = Navigator.of(context);
                  if (await confirm(
                    context,
                    tr('Delete workout?'),
                    tr('This workout and its results will be removed.'),
                    ok: tr('Delete'),
                    danger: true,
                  )) {
                    nav.pop();
                    st.deleteSession(s.id);
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(trName(s.dayName).toUpperCase(), style: disp(30)),
              Text(
                df('EEEE, HH:mm').format(s.start),
                style: const TextStyle(color: C.text2),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _edit(
                      context,
                      s,
                      tr('Duration'),
                      tr('min'),
                      s.durationMin,
                      (v) => s.durationMin = v,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _edit(
                      context,
                      s,
                      tr('Calories burned'),
                      tr('kcal'),
                      s.calories,
                      (v) {
                        s.calories = v;
                        s.kcalSrc = v == null ? null : KcalSrc.manual;
                      },
                      prefix: s.kcalApprox,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _edit(
                      context,
                      s,
                      tr('Avg HR'),
                      tr('bpm'),
                      s.avgHr,
                      (v) => s.avgHr = v,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _edit(
                      context,
                      s,
                      tr('Max HR'),
                      tr('bpm'),
                      s.maxHr,
                      (v) => s.maxHr = v,
                    ),
                  ),
                ],
              ),
              if (s.kcalNote != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                  child: Text(
                    s.kcalNote!,
                    style: const TextStyle(color: C.text3, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 10),
              WatchLinkTile(session: s),
              SectionTitle(tr('Exercises')),
              for (final e in s.entries)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: ExThumb(st.exercise(e.exerciseId), size: 44),
                  title: Text(exName(st.exercise(e.exerciseId))),
                  trailing: Text(
                    e.skipped
                        ? tr('skipped')
                        : describeResult(
                            st.exercise(e.exerciseId).kind,
                            e.weight,
                            e.reps,
                            e.seconds,
                          ),
                    style: e.skipped
                        ? const TextStyle(color: C.text3)
                        : disp(20),
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ExerciseDetailScreen(exerciseId: e.exerciseId),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
