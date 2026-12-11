import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../health/health_sync.dart';
import '../health/watch_match.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

class FinishScreen extends StatefulWidget {
  const FinishScreen({super.key});
  @override
  State<FinishScreen> createState() => _FinishScreenState();
}

class _FinishScreenState extends State<FinishScreen> {
  final st = AppStore.instance;
  late final Session s = st.active!;
  late final _dur = TextEditingController(
    text: DateTime.now().difference(s.start).inMinutes.toString(),
  );
  final _cal = TextEditingController();
  final _total = TextEditingController();
  final _avgHr = TextEditingController();
  final _maxHr = TextEditingController();
  WatchWorkout? _watch;
  bool _looking = false;
  String? _watchNote;

  @override
  void initState() {
    super.initState();
    if (HealthSync.instance.enabled) _fromWatch(quiet: true);
  }

  @override
  void dispose() {
    for (final c in [_dur, _cal, _total, _avgHr, _maxHr]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _fromWatch({bool quiet = false}) async {
    setState(() => _looking = true);
    final w = await HealthSync.instance.findFor(s.start, DateTime.now());
    if (!mounted) return;
    setState(() {
      _looking = false;
      if (w == null) {
        _watchNote = tr(
          'Watch workout not in {0} yet. Stop it on the watch and let Mi Fitness sync – the app adds the numbers later by itself.',
          [HealthSync.healthName],
        );
        return;
      }
      _watch = w;
      _watchNote = tr('From {0}: {1}, {2}', [
        w.sourceLabel,
        w.typeLabel,
        DateFormat('HH:mm').format(w.start),
      ]);
      void put(TextEditingController c, int? v) {
        if (v != null) c.text = '$v';
      }

      put(_dur, w.durationMin > 0 ? w.durationMin : null);
      put(_cal, w.activeKcal);
      put(_total, w.totalKcal);
      put(_avgHr, w.avgHr);
      put(_maxHr, w.maxHr);
    });
    if (!quiet && w == null && mounted)
      toast(context, tr('No watch workout found yet'));
  }

  List<(Exercise, SetEntry, SetEntry?)> get _improved {
    final out = <(Exercise, SetEntry, SetEntry?)>[];
    for (final e in s.entries) {
      if (e.skipped) continue;
      final prev = st.lastResult(e.exerciseId, excludeId: s.id)?.$1;
      out.add((st.exercise(e.exerciseId), e, prev));
    }
    return out;
  }

  bool _better(SetEntry e, SetEntry? p) {
    if (p == null) return false;
    if ((e.weight ?? 0) > (p.weight ?? 0) + 0.001) return true;
    if ((e.weight ?? 0) >= (p.weight ?? 0) - 0.001 &&
        (e.reps ?? 0) > (p.reps ?? 0)) {
      return true;
    }
    if ((e.seconds ?? 0) > (p.seconds ?? 0)) return true;
    return false;
  }

  void _save() {
    int? n(TextEditingController c) => int.tryParse(c.text.trim());
    HapticFeedback.heavyImpact();
    st.finishActive(
      durationMin: n(_dur),
      calories: n(_cal),
      totalKcal: n(_total),
      avgHr: n(_avgHr),
      maxHr: n(_maxHr),
      watchId: _watch?.id,
      watchSource: _watch?.source,
    );
    // the watch usually syncs a bit later: look again in the background
    if (HealthSync.instance.enabled) {
      Future.delayed(const Duration(seconds: 30), HealthSync.instance.sync);
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    toast(context, tr('Workout saved. Light weight, baby!'));
  }

  @override
  Widget build(BuildContext context) {
    final items = _improved;
    final prs = items.where((x) => _better(x.$2, x.$3)).length;
    final done = s.entries.where((e) => !e.skipped).length;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            children: [
              Center(child: Image.asset('assets/logo_mark.png', width: 88)),
              const SizedBox(height: 14),
              Center(
                child: Text(
                  'YEAH BUDDY!',
                  style: disp(52, color: C.red, spacing: 3),
                ),
              ),
              Center(
                child: Text(
                  s.dayName,
                  style: const TextStyle(color: C.text2, fontSize: 15),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      tr('Exercises'),
                      '$done',
                      unit: '/ ${s.exerciseOrder.length}',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      tr('Volume'),
                      fmtKg((s.volume / 100).round() / 10),
                      unit: 't',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      tr('Progress'),
                      '$prs',
                      unit: tr('up'),
                      valueColor: prs > 0 ? C.green : null,
                    ),
                  ),
                ],
              ),
              SectionTitle(tr('From your watch (optional)')),
              if (HealthSync.instance.enabled) ...[
                OutlinedButton.icon(
                  onPressed: _looking ? null : () => _fromWatch(),
                  icon: _looking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.watch),
                  label: Text(tr('Get from {0}', [HealthSync.healthName])),
                ),
                if (_watchNote != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 4),
                    child: Text(
                      _watchNote!,
                      style: TextStyle(
                        color: _watch != null ? C.green : C.text3,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: _field(
                      _dur,
                      tr('Duration'),
                      tr('min'),
                      Icons.timer_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(
                      _cal,
                      tr('Active'),
                      tr('kcal'),
                      Icons.local_fire_department_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _field(
                      _total,
                      tr('Total'),
                      tr('kcal'),
                      Icons.local_fire_department,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(
                      _avgHr,
                      tr('Avg HR'),
                      tr('bpm'),
                      Icons.favorite_border,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _field(
                      _maxHr,
                      tr('Max HR'),
                      tr('bpm'),
                      Icons.favorite,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(child: SizedBox()),
                ],
              ),
              if (items.isNotEmpty) ...[
                SectionTitle(tr('Results')),
                for (final (ex, e, p) in items)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: C.card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        ExThumb(ex, size: 42),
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
                                ),
                              ),
                              if (p != null)
                                Text(
                                  tr('was {0}', [
                                    describeResult(
                                      ex.kind,
                                      p.weight,
                                      p.reps,
                                      p.seconds,
                                    ),
                                  ]),
                                  style: const TextStyle(
                                    color: C.text3,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          describeResult(ex.kind, e.weight, e.reps, e.seconds),
                          style: disp(20),
                        ),
                        if (_better(e, p))
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: Icon(
                              Icons.trending_up,
                              color: C.green,
                              size: 20,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                height: 60,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded, size: 28),
                  label: Text(tr('SAVE WORKOUT'), style: disp(26, spacing: 2)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  final nav = Navigator.of(context);
                  if (await confirm(
                    context,
                    tr('Discard workout?'),
                    tr('Nothing from this workout will be saved.'),
                    ok: tr('Discard'),
                    danger: true,
                  )) {
                    st.discardActive();
                    nav.popUntil((r) => r.isFirst);
                  }
                },
                child: Text(tr('Discard'), style: TextStyle(color: C.text3)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController c,
    String label,
    String unit,
    IconData icon,
  ) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    style: disp(30),
    decoration: InputDecoration(
      labelText: label,
      suffixText: unit,
      prefixIcon: Icon(icon, color: C.red),
    ),
  );
}
