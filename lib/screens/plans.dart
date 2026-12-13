import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../onboarding/hints.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'library.dart';
import '../l10n.dart';

class PlansScreen extends StatelessWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(tr('PLANS'))),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: C.red,
          foregroundColor: Colors.white,
          onPressed: () {
            final p = Plan(
              id: newId('plan'),
              name: tr('New plan'),
              days: [PlanDay(id: newId('day'), name: tr('Day A'))],
            );
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PlanEditScreen(plan: p, isNew: true),
              ),
            );
          },
          icon: const Icon(Icons.add),
          label: Text(tr('New plan')),
        ),
        body: st.plans.isEmpty
            ? Center(
                child: Text(
                  tr('No plans yet'),
                  style: TextStyle(color: C.text2),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  HintCard(
                    id: Hints.plans,
                    icon: Icons.view_list_rounded,
                    title: tr('Plans'),
                    text: tr(
                      'The plan marked ACTIVE is used on the Train tab. Tap a plan to edit days and exercises, set starting weight and reps, or reorder by dragging.',
                    ),
                  ),
                  for (final p in st.plans)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _PlanCard(
                        plan: p,
                        active: p.id == st.activePlan?.id,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final Plan plan;
  final bool active;
  const _PlanCard({required this.plan, required this.active});

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    return Material(
      color: C.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PlanEditScreen(plan: plan.deepCopy()),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active ? C.red : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trName(plan.name).toUpperCase(),
                      style: disp(28),
                    ),
                  ),
                  if (active)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: C.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        tr('ACTIVE'),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          letterSpacing: 1.2,
                        ),
                      ),
                    )
                  else
                    TextButton(
                      onPressed: () => st.setActivePlan(plan.id),
                      child: Text(tr('Make active')),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tr('{0} days / cycle · next: Day {1}', [
                  plan.days.length,
                  plan.days.isEmpty ? '–' : Plan.letter(plan.nextDay),
                ]),
                style: const TextStyle(color: C.text2),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < plan.days.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text(
                          Plan.letter(i),
                          style: disp(20, color: C.red),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          trName(plan.days[i].name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: C.text),
                        ),
                      ),
                      Text(
                        tr('{0} ex', [plan.days[i].items.length]),
                        style: const TextStyle(color: C.text3),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlanEditScreen extends StatefulWidget {
  final Plan plan; // working copy
  final bool isNew;
  const PlanEditScreen({super.key, required this.plan, this.isNew = false});

  @override
  State<PlanEditScreen> createState() => _PlanEditScreenState();
}

class _PlanEditScreenState extends State<PlanEditScreen> {
  final st = AppStore.instance;
  late Plan p = widget.plan;
  late final _name = TextEditingController(text: p.name);
  bool _dirty = false;

  void _touch(VoidCallback f) {
    setState(f);
    _dirty = true;
  }

  void _save() {
    p.name = _name.text.trim().isEmpty ? 'Plan' : _name.text.trim();
    st.upsertPlan(p);
    _dirty = false;
    Navigator.pop(context);
  }

  Future<void> _addExercises(PlanDay d) async {
    final ids = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const LibraryScreen(pickMode: true)),
    );
    if (ids == null || ids.isEmpty) return;
    _touch(() {
      for (final id in ids) {
        final ex = st.exercise(id);
        d.items.add(
          PlanItem(
            id: newId('item'),
            exerciseId: id,
            sets: ex.kind == ExKind.time ? 1 : 3,
            weight: ex.kind == ExKind.weight ? null : 0,
            reps: ex.kind == ExKind.time ? null : 10,
            seconds: ex.kind == ExKind.time ? 60 : null,
          ),
        );
      }
    });
  }

  Future<void> _renameDay(PlanDay d) async {
    final c = TextEditingController(text: d.name);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Day name')),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    if (r != null && r.isNotEmpty) _touch(() => d.name = r);
  }

  Future<void> _editItem(PlanDay d, PlanItem it) async {
    final res = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ItemEditor(item: it),
    );
    if (!mounted) return;
    if (res == 'delete') {
      _touch(() => d.items.remove(it));
    } else if (res == 'swap') {
      final ids = await Navigator.push<List<String>>(
        context,
        MaterialPageRoute(
          builder: (_) => const LibraryScreen(pickMode: true, single: true),
        ),
      );
      if (ids != null && ids.isNotEmpty) {
        _touch(() => it.exerciseId = ids.first);
      }
    } else {
      _touch(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await confirm(
          context,
          tr('Discard changes?'),
          tr('Your edits to this plan will be lost.'),
          ok: tr('Discard'),
          danger: true,
        )) {
          _dirty = false;
          nav.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.isNew ? 'NEW PLAN' : tr('EDIT PLAN')),
          actions: [
            if (!widget.isNew)
              IconButton(
                tooltip: tr('Delete plan'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final nav = Navigator.of(context);
                  if (await confirm(
                    context,
                    tr('Delete plan?'),
                    tr('The plan will be removed. Your workout history stays.'),
                    ok: tr('Delete'),
                    danger: true,
                  )) {
                    st.deletePlan(p.id);
                    _dirty = false;
                    nav.pop();
                  }
                },
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
                onPressed: _save,
                child: Text(tr('Save')),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            TextField(
              controller: _name,
              onChanged: (_) => _dirty = true,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              decoration: InputDecoration(labelText: tr('Plan name')),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Text(
                tr(
                  'Days go in a cycle: A → B → C → A… whenever you train. Add as many days as you like.',
                ),
                style: TextStyle(color: C.text3, fontSize: 13),
              ),
            ),
            for (var di = 0; di < p.days.length; di++) _dayCard(di),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _touch(
                () => p.days.add(
                  PlanDay(
                    id: newId('day'),
                    name: tr('Day {0}', [Plan.letter(p.days.length)]),
                  ),
                ),
              ),
              icon: const Icon(Icons.add),
              label: Text(tr('Add training day')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayCard(int di) {
    final d = p.days[di];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: C.card,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(Plan.letter(di), style: disp(28)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => _renameDay(d),
                      child: Text(
                        trName(d.name),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    color: C.cardHi,
                    onSelected: (v) async {
                      switch (v) {
                        case 'rename':
                          _renameDay(d);
                        case 'up':
                          if (di > 0) {
                            _touch(
                              () => p.days.insert(di - 1, p.days.removeAt(di)),
                            );
                          }
                        case 'down':
                          if (di < p.days.length - 1) {
                            _touch(
                              () => p.days.insert(di + 1, p.days.removeAt(di)),
                            );
                          }
                        case 'dup':
                          _touch(() {
                            final c = PlanDay.fromJson(d.toJson());
                            p.days.insert(
                              di + 1,
                              PlanDay(
                                id: newId('day'),
                                name: tr('{0} (copy)', [c.name]),
                                items: c.items
                                    .map(
                                      (e) => PlanItem.fromJson({
                                        ...e.toJson(),
                                        'id': newId('item'),
                                      }),
                                    )
                                    .toList(),
                              ),
                            );
                          });
                        case 'delete':
                          if (await confirm(
                            context,
                            tr('Delete {0}?', [d.name]),
                            tr(
                              'Exercises of this day will be removed from the plan.',
                            ),
                            ok: tr('Delete'),
                            danger: true,
                          )) {
                            _touch(() => p.days.removeAt(di));
                          }
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'rename', child: Text(tr('Rename'))),
                      PopupMenuItem(
                        value: tr('up'),
                        child: Text(tr('Move up')),
                      ),
                      PopupMenuItem(
                        value: 'down',
                        child: Text(tr('Move down')),
                      ),
                      PopupMenuItem(value: 'dup', child: Text(tr('Duplicate'))),
                      PopupMenuItem(value: 'delete', child: Text(tr('Delete'))),
                    ],
                  ),
                ],
              ),
            ),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: d.items.length,
              onReorderItem: (a, b) => _touch(() {
                d.items.insert(b, d.items.removeAt(a));
              }),
              itemBuilder: (_, i) {
                final it = d.items[i];
                final ex = st.exercise(it.exerciseId);
                return Material(
                  key: ValueKey(it.id),
                  color: Colors.transparent,
                  child: ListTile(
                    contentPadding: const EdgeInsets.only(left: 12, right: 4),
                    leading: ExThumb(ex, size: 44),
                    title: Text(
                      exName(ex),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      tr('{0} sets · {1}', [
                        it.sets,
                        describeResult(ex.kind, it.weight, it.reps, it.seconds),
                      ]),
                      style: const TextStyle(color: C.text3),
                    ),
                    onTap: () => _editItem(d, it),
                    trailing: ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.drag_indicator, color: C.text3),
                      ),
                    ),
                  ),
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: TextButton.icon(
                onPressed: () => _addExercises(d),
                icon: const Icon(Icons.add),
                label: Text(tr('Add exercises')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemEditor extends StatefulWidget {
  final PlanItem item;
  const _ItemEditor({required this.item});
  @override
  State<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends State<_ItemEditor> {
  PlanItem get it => widget.item;

  @override
  Widget build(BuildContext context) {
    final ex = AppStore.instance.exercise(it.exerciseId);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExThumb(ex, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(exName(ex).toUpperCase(), style: disp(28)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _row(
              tr('Sets (incl. warm-up)'),
              '${it.sets}',
              () => setState(() => it.sets = (it.sets - 1).clamp(1, 20)),
              () => setState(() => it.sets = (it.sets + 1).clamp(1, 20)),
            ),
            if (ex.kind != ExKind.time) ...[
              _row(
                ex.kind == ExKind.bodyweight
                    ? tr('Extra weight (kg)')
                    : tr('Starting weight (kg)'),
                it.weight == null ? '–' : fmtKg(it.weight),
                () => setState(
                  () => it.weight = ((it.weight ?? 0) - 2.5).clamp(0, 9999),
                ),
                () => setState(() => it.weight = (it.weight ?? 0) + 2.5),
                onTapValue: () async {
                  final v = await askNumber(
                    context,
                    title: tr('Weight'),
                    initial: it.weight,
                    unit: tr('kg'),
                  );
                  if (v != null) setState(() => it.weight = v);
                },
              ),
              _row(
                tr('Reps'),
                '${it.reps ?? '–'}',
                () => setState(
                  () => it.reps = ((it.reps ?? 10) - 1).clamp(1, 999),
                ),
                () => setState(() => it.reps = (it.reps ?? 10) + 1),
              ),
            ] else
              _row(
                tr('Seconds'),
                '${it.seconds ?? 60}',
                () => setState(
                  () => it.seconds = ((it.seconds ?? 60) - 5).clamp(5, 3600),
                ),
                () => setState(() => it.seconds = (it.seconds ?? 60) + 5),
              ),
            const SizedBox(height: 6),
            Text(
              tr(
                'Starting values are only used until you log this exercise for the first time.',
              ),
              style: TextStyle(color: C.text3, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, 'swap'),
                    icon: const Icon(Icons.swap_horiz),
                    label: Text(tr('Replace')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: C.redHi),
                    onPressed: () => Navigator.pop(context, 'delete'),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(tr('Remove')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'ok'),
              child: Text(tr('Done')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    String label,
    String value,
    VoidCallback minus,
    VoidCallback plus, {
    VoidCallback? onTapValue,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: C.text2)),
        ),
        IconButton.filledTonal(
          onPressed: minus,
          icon: const Icon(Icons.remove),
        ),
        InkWell(
          onTap: onTapValue,
          child: SizedBox(
            width: 72,
            child: Text(value, textAlign: TextAlign.center, style: disp(32)),
          ),
        ),
        IconButton.filledTonal(onPressed: plus, icon: const Icon(Icons.add)),
      ],
    ),
  );
}
