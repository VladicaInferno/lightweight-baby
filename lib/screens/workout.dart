import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models.dart';
import '../onboarding/hints.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'finish.dart';
import '../l10n.dart';

class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen({super.key});
  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _Values {
  double? weight;
  int? reps;
  int? seconds;
  _Values(this.weight, this.reps, this.seconds);
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  final st = AppStore.instance;
  late final Session s = st.active!;
  late final PageController _pc = PageController(initialPage: s.currentIndex);
  final Map<String, _Values> _vals = {};

  /// Exercises the "Lightweight!" prompt was already shown for.
  final Set<String> _nudged = {};

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (st.settings.keepScreenOn) WakelockPlus.enable().catchError((_) {});
    if (Hints.seen(Hints.workout)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _maybeNudge(s.currentIndex),
      );
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showHintSheet(
          context,
          id: Hints.workout,
          title: tr('Workout mode'),
          points: [
            (
              Icons.history,
              tr('LAST TIME shows your previous result for this exercise.'),
            ),
            (
              Icons.add_circle_outline,
              tr(
                'Set the weight with −2.5 / −2 / +2 / +2.5 (tap the number to type it) and reps with the arrows.',
              ),
            ),
            (
              Icons.local_fire_department_outlined,
              tr(
                'Warm-up cards are just a hint. Log only the working set, then DONE · NEXT.',
              ),
            ),
            (
              Icons.swipe,
              tr(
                'Swipe to jump between exercises, the list icon shows them all. At the end enter duration and calories.',
              ),
            ),
          ],
        );
        _maybeNudge(s.currentIndex);
      });
    }
  }

  /// Reps from last time that mean "the weight is too light now".
  static const nudgeReps = 12;

  /// "Lightweight!" prompt: last time this exercise (in any plan) was done
  /// for [nudgeReps]+ reps and the weight has not been raised yet.
  Future<void> _maybeNudge(int index) async {
    if (!mounted || index < 0 || index >= s.exerciseOrder.length) return;
    final exId = s.exerciseOrder[index];
    final ex = st.exercise(exId);
    if (!ex.progressesByWeight || _nudged.contains(exId)) return;
    if (s.entryFor(exId) != null) return;
    final last = st.lastResult(exId, excludeId: s.id)?.$1;
    final lw = last?.weight;
    if (last == null || lw == null || (last.reps ?? 0) < nudgeReps) return;
    final v = _valuesFor(exId);
    if ((v.weight ?? 0) > lw + 0.001) return;
    _nudged.add(exId);
    // let the page settle after a swipe
    await Future.delayed(const Duration(milliseconds: 350));
    if (!mounted || s.currentIndex != index) {
      _nudged.remove(exId);
      return;
    }
    final add = await showLightweightNudge(
      context,
      exercise: ex,
      weight: lw,
      reps: last.reps!,
    );
    if (add == null || !mounted) return;
    HapticFeedback.heavyImpact();
    setState(() => v.weight = (((v.weight ?? 0) + add) * 100).round() / 100);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WakelockPlus.disable().catchError((_) {});
    _pc.dispose();
    super.dispose();
  }

  _Values _valuesFor(String exId) {
    return _vals.putIfAbsent(exId, () {
      final rec = s.entryFor(exId);
      if (rec != null && !rec.skipped) {
        return _Values(rec.weight, rec.reps, rec.seconds);
      }
      final last = st.lastResult(exId, excludeId: s.id);
      if (last != null) {
        return _Values(last.$1.weight, last.$1.reps, last.$1.seconds);
      }
      final it = st.planItemFor(s, exId);
      final ex = st.exercise(exId);
      return _Values(
        it?.weight ?? (ex.kind == ExKind.weight ? 20 : 0),
        it?.reps ?? 10,
        it?.seconds ?? 60,
      );
    });
  }

  void _done(int index) {
    final exId = s.exerciseOrder[index];
    final ex = st.exercise(exId);
    final v = _valuesFor(exId);
    HapticFeedback.mediumImpact();
    st.recordEntry(
      s,
      SetEntry(
        id: s.entryFor(exId)?.id ?? newId('set'),
        exerciseId: exId,
        weight: ex.kind == ExKind.time ? null : v.weight,
        reps: ex.kind == ExKind.time ? null : v.reps,
        seconds: ex.kind == ExKind.time ? v.seconds : null,
        time: DateTime.now(),
      ),
    );
    _advance(index);
  }

  void _skip(int index) {
    final exId = s.exerciseOrder[index];
    st.recordEntry(
      s,
      SetEntry(
        id: s.entryFor(exId)?.id ?? newId('set'),
        exerciseId: exId,
        skipped: true,
        time: DateTime.now(),
      ),
    );
    _advance(index);
  }

  void _advance(int index) {
    if (index >= s.exerciseOrder.length - 1) {
      _finish();
    } else {
      _pc.animateToPage(
        index + 1,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _finish() async {
    await Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => const FinishScreen()));
  }

  Future<void> _close() async {
    final r = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr('LEAVE WORKOUT?'), style: disp(28)),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'finish'),
                  icon: const Icon(Icons.flag),
                  label: Text(tr('Finish workout now')),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'later'),
                  icon: const Icon(Icons.pause),
                  label: Text(tr('Continue later')),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'discard'),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(tr('Discard workout')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (r) {
      case 'finish':
        _finish();
      case 'later':
        Navigator.pop(context);
      case 'discard':
        if (await confirm(
          context,
          tr('Discard workout?'),
          tr('Nothing from this workout will be saved.'),
          ok: tr('Discard'),
          danger: true,
        )) {
          st.discardActive();
          if (mounted) Navigator.pop(context);
        }
    }
  }

  void _showList() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (_, sc) => ListView.builder(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          itemCount: s.exerciseOrder.length,
          itemBuilder: (_, i) {
            final ex = st.exercise(s.exerciseOrder[i]);
            final e = s.entryFor(ex.id);
            final cur = i == s.currentIndex;
            return ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              tileColor: cur ? C.redDim : null,
              leading: ExThumb(ex, size: 44),
              title: Text(exName(ex)),
              subtitle: Text(
                e == null
                    ? tr(ex.muscle)
                    : e.skipped
                    ? tr('Skipped')
                    : describeResult(ex.kind, e.weight, e.reps, e.seconds),
                style: TextStyle(color: e == null ? C.text3 : C.text2),
              ),
              trailing: e == null
                  ? null
                  : Icon(
                      e.skipped
                          ? Icons.remove_circle_outline
                          : Icons.check_circle,
                      color: e.skipped ? C.text3 : C.red,
                    ),
              onTap: () {
                Navigator.pop(ctx);
                _pc.jumpToPage(i);
              },
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: C.bg,
        body: SafeArea(
          child: Column(
            children: [
              _TopBar(session: s, onClose: _close, onList: _showList),
              Expanded(
                child: PageView.builder(
                  controller: _pc,
                  itemCount: s.exerciseOrder.length,
                  onPageChanged: (i) {
                    setState(() => s.currentIndex = i);
                    st.save();
                    _maybeNudge(i);
                  },
                  itemBuilder: (_, i) {
                    final exId = s.exerciseOrder[i];
                    return _ExercisePage(
                      key: ValueKey('$exId#$i'),
                      session: s,
                      index: i,
                      exercise: st.exercise(exId),
                      planItem: st.planItemFor(s, exId),
                      values: _valuesFor(exId),
                      onChanged: () => setState(() {}),
                      onDone: () => _done(i),
                      onSkip: () => _skip(i),
                      isLast: i == s.exerciseOrder.length - 1,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatefulWidget {
  final Session session;
  final VoidCallback onClose;
  final VoidCallback onList;
  const _TopBar({
    required this.session,
    required this.onClose,
    required this.onList,
  });
  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  late final Timer _t = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final el = DateTime.now().difference(s.start);
    final h = el.inHours, m = el.inMinutes % 60, sec = el.inSeconds % 60;
    final clock = h > 0
        ? '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}'
        : '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    final n = s.exerciseOrder.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: widget.onClose,
                icon: const Icon(Icons.close),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      trName(s.dayName).toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: C.text2,
                        fontSize: 12,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(clock, style: disp(24, color: C.red, spacing: 2)),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onList,
                icon: const Icon(Icons.format_list_bulleted),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    child: Container(
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        color: () {
                          final e = s.entryFor(s.exerciseOrder[i]);
                          if (i == s.currentIndex) return C.text;
                          if (e == null) return C.line;
                          return e.skipped ? C.text3 : C.red;
                        }(),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExercisePage extends StatefulWidget {
  final Session session;
  final int index;
  final Exercise exercise;
  final PlanItem? planItem;
  final _Values values;
  final VoidCallback onChanged, onDone, onSkip;
  final bool isLast;

  const _ExercisePage({
    super.key,
    required this.session,
    required this.index,
    required this.exercise,
    required this.planItem,
    required this.values,
    required this.onChanged,
    required this.onDone,
    required this.onSkip,
    required this.isLast,
  });

  @override
  State<_ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<_ExercisePage> {
  final st = AppStore.instance;
  final Set<int> _warmDone = {};
  Timer? _sw;
  int _swStart = 0;

  @override
  void dispose() {
    _sw?.cancel();
    super.dispose();
  }

  _Values get v => widget.values;
  Exercise get ex => widget.exercise;

  void _addWeight(double d) {
    HapticFeedback.selectionClick();
    setState(() {
      final w = ((v.weight ?? 0) + d);
      v.weight = (w < 0 ? 0 : (w * 100).round() / 100).toDouble();
    });
    widget.onChanged();
  }

  void _addReps(int d) {
    HapticFeedback.selectionClick();
    setState(() => v.reps = ((v.reps ?? 0) + d).clamp(0, 999));
    widget.onChanged();
  }

  void _addSec(int d) {
    HapticFeedback.selectionClick();
    setState(() => v.seconds = ((v.seconds ?? 0) + d).clamp(0, 36000));
  }

  void _toggleStopwatch() {
    if (_sw != null) {
      _sw!.cancel();
      setState(() => _sw = null);
      HapticFeedback.heavyImpact();
      return;
    }
    _swStart = DateTime.now().millisecondsSinceEpoch;
    setState(() => v.seconds = 0);
    _sw = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final s = ((DateTime.now().millisecondsSinceEpoch - _swStart) / 1000)
          .floor();
      if (s != v.seconds) setState(() => v.seconds = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final last = st.lastResult(ex.id, excludeId: widget.session.id);
    final rec = widget.session.entryFor(ex.id);
    final size = MediaQuery.sizeOf(context);
    final imgH = (size.width - 32) * 0.56 > size.height * 0.21
        ? size.height * 0.21
        : (size.width - 32) * 0.56;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            children: [
              SizedBox(
                height: imgH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExerciseAnim(ex, radius: 22),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${widget.index + 1} / ${widget.session.exerciseOrder.length}',
                          style: disp(18, spacing: 1.5),
                        ),
                      ),
                    ),
                    if (ex.instructions.isNotEmpty)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black.withValues(
                              alpha: 0.7,
                            ),
                          ),
                          onPressed: () => _showHowTo(context),
                          icon: const Icon(Icons.info_outline, size: 20),
                        ),
                      ),
                    if (rec != null)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: rec.skipped ? C.cardHi : C.red,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            rec.skipped ? 'SKIPPED' : tr('LOGGED ✓'),
                            style: disp(16, spacing: 1.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                exName(ex).toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: disp(34, spacing: 1),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  tr(ex.muscle),
                  if (widget.planItem != null && ex.kind != ExKind.time)
                    tr('{0} sets incl. warm-up', [widget.planItem!.sets]),
                  if (ex.kind == ExKind.bodyweight) 'bodyweight',
                  if (ex.kind == ExKind.time) 'timed',
                ].join(' · '),
                style: const TextStyle(color: C.text2, fontSize: 13),
              ),
              const SizedBox(height: 10),
              _LastBox(exercise: ex, last: last, planItem: widget.planItem),
              if (ex.kind == ExKind.weight && st.settings.showWarmups) ...[
                const SizedBox(height: 8),
                _warmups(),
              ],
              const SizedBox(height: 10),
              if (ex.kind == ExKind.time)
                _timeControls()
              else ...[
                _weightControls(last?.$1),
                const SizedBox(height: 10),
                _repsControls(last?.$1),
              ],
            ],
          ),
        ),
        // bottom actions
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(
            children: [
              SizedBox(
                height: 62,
                child: OutlinedButton(
                  onPressed: widget.onSkip,
                  child: Text(tr('Skip')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 62,
                  child: FilledButton.icon(
                    onPressed: () {
                      _sw?.cancel();
                      _sw = null;
                      widget.onDone();
                    },
                    icon: Icon(
                      widget.isLast ? Icons.flag_rounded : Icons.check_rounded,
                      size: 28,
                    ),
                    label: Text(
                      widget.isLast ? tr('DONE · FINISH') : tr('DONE · NEXT'),
                      style: disp(26, spacing: 2),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showHowTo(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        builder: (_, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
          children: [
            Text(tr('HOW TO'), style: disp(28, color: C.red)),
            const SizedBox(height: 12),
            for (var i = 0; i < ex.instructions.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${i + 1}', style: disp(22, color: C.red)),
                    const SizedBox(width: 12),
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
        ),
      ),
    );
  }

  Widget _warmups() {
    final w = v.weight ?? 0;
    double r(double x) {
      final step = w >= 40 ? 2.5 : 1.0;
      return (x / step).round() * step;
    }

    final cols = [
      (tr('WARM-UP 1'), w > 0 ? fmtKg(r(w * 0.5)) : 'light', '× 10–12'),
      (tr('WARM-UP 2'), w > 0 ? fmtKg(r(w * 0.75)) : 'medium', '× 5–6'),
      (tr('WORKING'), fmtKg(w), '× 8–10'),
    ];
    return Row(
      children: [
        for (var i = 0; i < cols.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: i == 2 ? C.redDim : C.surface,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: i == 2
                    ? null
                    : () => setState(() {
                        HapticFeedback.selectionClick();
                        _warmDone.contains(i)
                            ? _warmDone.remove(i)
                            : _warmDone.add(i);
                      }),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              cols[i].$1,
                              style: TextStyle(
                                color: i == 2 ? C.redHi : C.text3,
                                fontSize: 10.5,
                                letterSpacing: 1,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Icon(
                            i == 2
                                ? Icons.local_fire_department
                                : (_warmDone.contains(i)
                                      ? Icons.check_circle
                                      : Icons.circle_outlined),
                            size: 16,
                            color: i == 2 || _warmDone.contains(i)
                                ? C.red
                                : C.text3,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: cols[i].$2,
                              style: disp(
                                22,
                                color: i < 2 && _warmDone.contains(i)
                                    ? C.text3
                                    : C.text,
                              ),
                            ),
                            if (w > 0)
                              TextSpan(
                                text: tr(' kg'),
                                style: const TextStyle(
                                  color: C.text3,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        cols[i].$3,
                        style: const TextStyle(color: C.text2, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _delta(String text, bool up) => Container(
    margin: const EdgeInsets.only(left: 8),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: up ? const Color(0xFF0F2E1C) : C.redDim,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: up ? C.green : C.redHi,
        fontWeight: FontWeight.w800,
        fontSize: 13,
      ),
    ),
  );

  Widget _weightControls(SetEntry? last) {
    final bw = ex.kind == ExKind.bodyweight;
    final w = v.weight ?? 0;
    final diff = last?.weight == null ? null : w - (last!.weight ?? 0);
    final big = bw && w == 0 ? 'BW' : fmtKg(w);
    return _ControlCard(
      label: bw ? 'EXTRA WEIGHT' : tr('WEIGHT'),
      trailing: diff != null && diff.abs() > 0.001
          ? _delta(
              '${diff > 0 ? '+' : '−'}${fmtKg(diff.abs())} ${tr('kg')}',
              diff > 0,
            )
          : null,
      child: Column(
        children: [
          GestureDetector(
            onTap: () async {
              final n = await askNumber(
                context,
                title: bw ? 'Extra weight' : tr('Working weight'),
                initial: w,
                unit: tr('kg'),
              );
              if (n != null) {
                setState(() => v.weight = n);
                widget.onChanged();
              }
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(big, style: disp(66, spacing: 0)),
                if (!(bw && w == 0)) ...[
                  const SizedBox(width: 6),
                  Text(tr('kg'), style: disp(28, color: C.text2)),
                ],
                const SizedBox(width: 8),
                const Icon(Icons.edit, size: 18, color: C.text3),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _stepBtn('−2.5', () => _addWeight(-2.5), muted: true),
              const SizedBox(width: 8),
              _stepBtn('−2', () => _addWeight(-2), muted: true),
              const SizedBox(width: 8),
              _stepBtn('+2', () => _addWeight(2)),
              const SizedBox(width: 8),
              _stepBtn('+2.5', () => _addWeight(2.5)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _repsControls(SetEntry? last) {
    final reps = v.reps ?? 0;
    final diff = last?.reps == null ? null : reps - last!.reps!;
    return _ControlCard(
      label: tr('REPS'),
      trailing: diff != null && diff != 0
          ? _delta('${diff > 0 ? '+' : '−'}${diff.abs()}', diff > 0)
          : null,
      child: Row(
        children: [
          _roundBtn(Icons.keyboard_arrow_down_rounded, () => _addReps(-1)),
          Expanded(
            child: GestureDetector(
              onTap: () async {
                final n = await askNumber(
                  context,
                  title: tr('Reps'),
                  initial: reps.toDouble(),
                  decimal: false,
                );
                if (n != null) {
                  setState(() => v.reps = n.round());
                  widget.onChanged();
                }
              },
              child: Text(
                '$reps',
                textAlign: TextAlign.center,
                style: disp(66, spacing: 0),
              ),
            ),
          ),
          _roundBtn(Icons.keyboard_arrow_up_rounded, () => _addReps(1)),
        ],
      ),
    );
  }

  Widget _timeControls() {
    final sec = v.seconds ?? 0;
    final running = _sw != null;
    return _ControlCard(
      label: tr('TIME'),
      child: Column(
        children: [
          GestureDetector(
            onTap: running
                ? null
                : () async {
                    final n = await askNumber(
                      context,
                      title: tr('Seconds'),
                      initial: sec.toDouble(),
                      decimal: false,
                      unit: 's',
                    );
                    if (n != null) setState(() => v.seconds = n.round());
                  },
            child: Text(
              '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}',
              style: disp(66, spacing: 0, color: running ? C.red : C.text),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _stepBtn(
                tr('−5s'),
                running ? null : () => _addSec(-5),
                muted: true,
              ),
              const SizedBox(width: 8),
              _stepBtn(tr('+5s'), running ? null : () => _addSec(5)),
              const SizedBox(width: 8),
              _stepBtn(tr('+15s'), running ? null : () => _addSec(15)),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: running ? C.red : C.line),
              ),
              onPressed: _toggleStopwatch,
              icon: Icon(running ? Icons.stop_rounded : Icons.timer_outlined),
              label: Text(running ? 'Stop' : tr('Start stopwatch')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepBtn(String t, VoidCallback? onTap, {bool muted = false}) =>
      Expanded(
        child: SizedBox(
          height: 48,
          child: Material(
            color: muted ? C.surface : C.cardHi,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Center(
                child: Text(
                  t,
                  style: disp(
                    24,
                    color: onTap == null ? C.text3 : (muted ? C.text2 : C.text),
                    spacing: 1,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _roundBtn(IconData icon, VoidCallback onTap) => SizedBox(
    width: 60,
    height: 60,
    child: Material(
      color: C.cardHi,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Icon(icon, size: 38, color: C.text),
      ),
    ),
  );
}

class _ControlCard extends StatelessWidget {
  final String label;
  final Widget child;
  final Widget? trailing;
  const _ControlCard({required this.label, required this.child, this.trailing});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: C.card,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: C.text3,
                fontSize: 12,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            ?trailing,
          ],
        ),
        child,
      ],
    ),
  );
}

class _LastBox extends StatelessWidget {
  final Exercise exercise;
  final (SetEntry, Session)? last;
  final PlanItem? planItem;
  const _LastBox({
    required this.exercise,
    required this.last,
    required this.planItem,
  });

  @override
  Widget build(BuildContext context) {
    final String title;
    final String value;
    final String sub;
    if (last != null) {
      title = tr('LAST TIME');
      value = describeResult(
        exercise.kind,
        last!.$1.weight,
        last!.$1.reps,
        last!.$1.seconds,
      );
      sub = df('d MMM').format(last!.$2.start);
    } else if (planItem != null) {
      title = tr('FIRST TIME · FROM PLAN');
      value = describeResult(
        exercise.kind,
        planItem!.weight,
        planItem!.reps,
        planItem!.seconds,
      );
      sub = tr('adjust & log');
    } else {
      title = tr('FIRST TIME');
      value = tr('Enter your result');
      sub = '';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.redDim, width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(Icons.history_rounded, color: C.red),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: C.text3,
                    fontSize: 11,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(value, style: disp(24)),
              ],
            ),
          ),
          Text(sub, style: const TextStyle(color: C.text2, fontSize: 12)),
        ],
      ),
    );
  }
}

/// The "Lightweight!" pop-up. Returns the kg to add, or null.
Future<double?> showLightweightNudge(
  BuildContext context, {
  required Exercise exercise,
  required double weight,
  required int reps,
}) => showDialog<double>(
  context: context,
  barrierColor: Colors.black.withValues(alpha: 0.85),
  builder: (ctx) => Dialog(
    backgroundColor: C.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: const BorderSide(color: C.red, width: 1.5),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.fitness_center_rounded, color: C.red, size: 40),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(
              tr('LIGHTWEIGHT!'),
              style: disp(54, color: C.red, spacing: 2),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Last time: {0}. That was too easy – time to go heavier!', [
              describeResult(exercise.kind, weight, reps, null),
            ]),
            textAlign: TextAlign.center,
            style: const TextStyle(color: C.text2, fontSize: 15, height: 1.35),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (final d in const [2.0, 2.5, 5.0]) ...[
                if (d != 2.0) const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: FilledButton(
                      style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => Navigator.pop(ctx, d),
                      child: Text('+${fmtKg(d)}', style: disp(26)),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Not now'), style: const TextStyle(color: C.text3)),
          ),
        ],
      ),
    ),
  ),
);
