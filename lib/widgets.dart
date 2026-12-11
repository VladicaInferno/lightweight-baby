import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'theme.dart';
import 'l10n.dart';

/// Two-frame looping animation (start ⇄ end position) built from the
/// exercise photos. Works like a GIF but stays tiny and fully offline.
class ExerciseAnim extends StatefulWidget {
  final Exercise exercise;
  final double radius;
  final bool animate;
  final BoxFit fit;
  const ExerciseAnim(
    this.exercise, {
    super.key,
    this.radius = 20,
    this.animate = true,
    this.fit = BoxFit.cover,
  });

  @override
  State<ExerciseAnim> createState() => _ExerciseAnimState();
}

class _ExerciseAnimState extends State<ExerciseAnim> {
  Timer? _t;
  int _frame = 0;

  @override
  void initState() {
    super.initState();
    _setup();
  }

  @override
  void didUpdateWidget(covariant ExerciseAnim old) {
    super.didUpdateWidget(old);
    if (old.exercise.id != widget.exercise.id ||
        old.animate != widget.animate) {
      _frame = 0;
      _setup();
    }
  }

  void _setup() {
    _t?.cancel();
    if (widget.animate && widget.exercise.images.length > 1) {
      _t = Timer.periodic(const Duration(milliseconds: 1100), (_) {
        if (mounted) setState(() => _frame = (_frame + 1) % 2);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final imgs = widget.exercise.images;
    Widget child;
    if (imgs.isEmpty) {
      child = MusclePlaceholder(widget.exercise.muscle);
    } else {
      child = Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < imgs.length && i < 2; i++)
            AnimatedOpacity(
              opacity: i == _frame || imgs.length == 1 ? 1 : 0,
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeInOut,
              child: Image.asset(
                imgs[i],
                fit: widget.fit,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) =>
                    MusclePlaceholder(widget.exercise.muscle),
              ),
            ),
          // subtle darkening at the bottom so it melts into the black UI
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0x66000000),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: ColoredBox(color: C.card, child: child),
    );
  }
}

IconData muscleIcon(String muscle) => switch (muscle) {
  'Core' => Icons.self_improvement,
  'Legs' || 'Glutes' || 'Calves' => Icons.directions_walk,
  'Back' || 'Traps' => Icons.rowing,
  _ => Icons.fitness_center,
};

class MusclePlaceholder extends StatelessWidget {
  final String muscle;
  const MusclePlaceholder(this.muscle, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [C.redDim, C.card],
      ),
    ),
    child: LayoutBuilder(
      builder: (_, c) => Center(
        child: Icon(
          muscleIcon(muscle),
          color: C.red,
          size: (c.biggest.shortestSide * 0.4).clamp(16, 96),
        ),
      ),
    ),
  );
}

class ExThumb extends StatelessWidget {
  final Exercise exercise;
  final double size;
  const ExThumb(this.exercise, {super.key, this.size = 52});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ExerciseAnim(exercise, radius: 12, animate: false),
  );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
    child: Row(
      children: [
        Container(width: 4, height: 18, color: C.red),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: disp(20, color: C.text2, spacing: 2),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String? unit;
  final Color? valueColor;
  const StatTile(
    this.label,
    this.value, {
    super.key,
    this.unit,
    this.valueColor,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: C.card,
      borderRadius: BorderRadius.circular(16),
    ),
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
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: disp(30, color: valueColor ?? C.text),
              ),
            ),
            if (unit != null) ...[
              const SizedBox(width: 4),
              Text(unit!, style: const TextStyle(color: C.text2, fontSize: 13)),
            ],
          ],
        ),
      ],
    ),
  );
}

/// Asks for a number. Accepts "," or "." as decimal separator.
Future<double?> askNumber(
  BuildContext context, {
  required String title,
  double? initial,
  String? unit,
  bool decimal = true,
}) {
  final ctl = TextEditingController(
    text: initial == null
        ? ''
        : (decimal ? fmtKg(initial) : initial.round().toString()),
  );
  ctl.selection = TextSelection(baseOffset: 0, extentOffset: ctl.text.length);
  return showDialog<double>(
    context: context,
    builder: (ctx) {
      void submit() {
        final v = double.tryParse(ctl.text.replaceAll(',', '.').trim());
        Navigator.pop(ctx, v);
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          inputFormatters: [
            FilteringTextInputFormatter.allow(
              RegExp(decimal ? r'[0-9.,]' : r'[0-9]'),
            ),
          ],
          style: disp(40),
          textAlign: TextAlign.center,
          decoration: InputDecoration(suffixText: unit),
          onSubmitted: (_) => submit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Cancel')),
          ),
          FilledButton(onPressed: submit, child: Text(tr('OK'))),
        ],
      );
    },
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String body, {
  String? ok,
  bool danger = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body, style: const TextStyle(color: C.text2)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(tr('Cancel'), style: TextStyle(color: C.text2)),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: C.redHi)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok ?? tr('OK')),
        ),
      ],
    ),
  );
  return r ?? false;
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Describes a result compactly: "70 kg × 8", "BW × 15", "BW+25 kg × 8", "60s".
String describeResult(ExKind kind, double? w, int? reps, int? sec) {
  switch (kind) {
    case ExKind.time:
      return sec == null ? '–' : fmtSeconds(sec);
    case ExKind.bodyweight:
      final load = (w == null || w == 0)
          ? tr('BW')
          : '${tr('BW')}+${fmtKg(w)} ${tr('kg')}';
      return reps == null ? load : '$load × $reps';
    case ExKind.weight:
      return '${fmtKg(w)} ${tr('kg')} × ${reps ?? '–'}';
  }
}
