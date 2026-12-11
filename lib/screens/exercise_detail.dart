import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../chart.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

class ExerciseDetailScreen extends StatefulWidget {
  final String exerciseId;
  const ExerciseDetailScreen({super.key, required this.exerciseId});
  @override
  State<ExerciseDetailScreen> createState() => _ExerciseDetailScreenState();
}

enum _Metric { weight, e1rm, reps }

class _ExerciseDetailScreenState extends State<ExerciseDetailScreen> {
  final st = AppStore.instance;
  _Metric _m = _Metric.weight;

  @override
  Widget build(BuildContext context) {
    final ex = st.exercise(widget.exerciseId);
    final hist = st.history(ex.id);
    final best = st.best(ex.id);
    final last = hist.isEmpty ? null : hist.last.$1;
    final first = hist.isEmpty ? null : hist.first.$1;

    final metric = ex.kind == ExKind.time ? _Metric.reps : _m;
    final pts = <TrendPoint>[];
    for (final (e, s) in hist) {
      final double? y = switch (metric) {
        _Metric.weight => e.weight,
        _Metric.e1rm => e.e1rm,
        _Metric.reps =>
          (ex.kind == ExKind.time ? e.seconds : e.reps)?.toDouble(),
      };
      if (y != null) pts.add(TrendPoint(s.start, y));
    }
    final unit = switch (metric) {
      _Metric.reps => ex.kind == ExKind.time ? 's' : tr('reps'),
      _ => tr('kg'),
    };
    double? gain;
    if (first != null &&
        last != null &&
        first.weight != null &&
        last.weight != null) {
      gain = last.weight! - first.weight!;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(exName(ex).toUpperCase(), overflow: TextOverflow.ellipsis),
        actions: [
          if (ex.custom)
            IconButton(
              tooltip: tr('Delete exercise'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final nav = Navigator.of(context);
                if (await confirm(
                  context,
                  tr('Delete exercise?'),
                  tr(
                    'Remove "{0}" from your library. Logged results stay in history.',
                    [exName(ex)],
                  ),
                  ok: tr('Delete'),
                  danger: true,
                )) {
                  st.deleteCustomExercise(ex.id);
                  nav.pop();
                }
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          AspectRatio(aspectRatio: 1.5, child: ExerciseAnim(ex, radius: 22)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              Chip(label: Text(tr(ex.muscle))),
              if (ex.equipment.isNotEmpty) Chip(label: Text(ex.equipment)),
              if (ex.kind != ExKind.weight)
                Chip(
                  label: Text(
                    ex.kind == ExKind.time ? 'Timed' : tr('Bodyweight'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  tr('Last'),
                  last == null
                      ? '–'
                      : describeResult(
                          ex.kind,
                          last.weight,
                          last.reps,
                          last.seconds,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  tr('Best'),
                  best == null
                      ? '–'
                      : describeResult(
                          ex.kind,
                          best.weight,
                          best.reps,
                          best.seconds,
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  tr('Est. 1RM'),
                  best?.e1rm == null
                      ? '–'
                      : fmtKg((best!.e1rm! * 2).round() / 2),
                  unit: best?.e1rm == null ? null : tr('kg'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  tr('Total gain'),
                  gain == null ? '–' : '${gain >= 0 ? '+' : ''}${fmtKg(gain)}',
                  unit: gain == null ? null : tr('kg'),
                  valueColor: gain == null
                      ? null
                      : (gain > 0 ? C.green : (gain < 0 ? C.redHi : null)),
                ),
              ),
            ],
          ),
          SectionTitle(
            tr('Progress'),
            trailing: Text(
              tr('{0} sessions', [hist.length]),
              style: const TextStyle(color: C.text3),
            ),
          ),
          if (ex.kind != ExKind.time)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SegmentedButton<_Metric>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _Metric.weight,
                    label: Text(tr('Weight')),
                  ),
                  ButtonSegment(
                    value: _Metric.e1rm,
                    label: Text(tr('Est. 1RM')),
                  ),
                  ButtonSegment(value: _Metric.reps, label: Text(tr('Reps'))),
                ],
                selected: {_m},
                onSelectionChanged: (s) => setState(() => _m = s.first),
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(4, 16, 16, 8),
            decoration: BoxDecoration(
              color: C.card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: TrendChart(raw: pts, unit: unit, height: 220),
          ),
          if (hist.isNotEmpty) ...[
            SectionTitle(tr('History')),
            for (final (e, s) in hist.reversed)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(
                  describeResult(ex.kind, e.weight, e.reps, e.seconds),
                  style: disp(22),
                ),
                subtitle: Text(
                  '${DateFormat('EEE, d MMM yyyy').format(s.start)} · ${s.dayName}',
                  style: const TextStyle(color: C.text3),
                ),
              ),
          ],
          if (ex.instructions.isNotEmpty) ...[
            SectionTitle(tr('How to')),
            for (var i = 0; i < ex.instructions.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text('${i + 1}', style: disp(20, color: C.red)),
                    ),
                    Expanded(
                      child: Text(
                        ex.instructions[i],
                        style: const TextStyle(color: C.text2, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
