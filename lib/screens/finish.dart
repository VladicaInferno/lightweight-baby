import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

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

  @override
  void dispose() {
    _dur.dispose();
    _cal.dispose();
    super.dispose();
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
    final d = int.tryParse(_dur.text.trim());
    final c = int.tryParse(_cal.text.trim());
    HapticFeedback.heavyImpact();
    st.finishActive(durationMin: d, calories: c);
    Navigator.of(context).popUntil((r) => r.isFirst);
    toast(context, 'Workout saved. Light weight, baby!');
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
                      'Exercises',
                      '$done',
                      unit: '/ ${s.exerciseOrder.length}',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      'Volume',
                      fmtKg((s.volume / 100).round() / 10),
                      unit: 't',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      'Progress',
                      '$prs',
                      unit: 'up',
                      valueColor: prs > 0 ? C.green : null,
                    ),
                  ),
                ],
              ),
              const SectionTitle('From your watch'),
              Row(
                children: [
                  Expanded(
                    child: _field(
                      _dur,
                      'Duration',
                      'min',
                      Icons.timer_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _field(
                      _cal,
                      'Calories',
                      'kcal',
                      Icons.local_fire_department_outlined,
                    ),
                  ),
                ],
              ),
              if (items.isNotEmpty) ...[
                const SectionTitle('Results'),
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
                                ex.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (p != null)
                                Text(
                                  'was ${describeResult(ex.kind, p.weight, p.reps, p.seconds)}',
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
                  label: Text('SAVE WORKOUT', style: disp(26, spacing: 2)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  final nav = Navigator.of(context);
                  if (await confirm(
                    context,
                    'Discard workout?',
                    'Nothing from this workout will be saved.',
                    ok: 'Discard',
                    danger: true,
                  )) {
                    st.discardActive();
                    nav.popUntil((r) => r.isFirst);
                  }
                },
                child: const Text('Discard', style: TextStyle(color: C.text3)),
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
