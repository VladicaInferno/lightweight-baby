import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../chart.dart';
import '../health/health_data.dart';
import '../onboarding/hints.dart';
import '../models.dart';
import '../notifications.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

/// Dialog to log (or edit) a weigh-in.
Future<void> logBodyWeight(
  BuildContext context, {
  BodyWeightEntry? edit,
}) async {
  final st = AppStore.instance;
  var date = edit?.date ?? dateOnly(DateTime.now());
  final prev =
      edit?.kg ?? (st.bodyWeights.isEmpty ? null : st.bodyWeights.last.kg);
  final ctl = TextEditingController(text: prev == null ? '' : fmtKg(prev));
  ctl.selection = TextSelection(baseOffset: 0, extentOffset: ctl.text.length);

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        void bump(double d) {
          final v = double.tryParse(ctl.text.replaceAll(',', '.')) ?? prev ?? 0;
          final n = ((v + d) * 10).round() / 10;
          ctl.text = fmtKg(n);
          HapticFeedback.selectionClick();
        }

        void save() {
          final v = double.tryParse(ctl.text.replaceAll(',', '.').trim());
          if (v == null || v <= 0) return;
          if (edit != null && edit.date != date) st.deleteBodyWeight(edit.date);
          st.setBodyWeight(date, v);
          Navigator.pop(ctx);
        }

        return AlertDialog(
          title: Text(tr('Body weight')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                textAlign: TextAlign.center,
                style: disp(56),
                decoration: InputDecoration(suffixText: tr('kg')),
                onSubmitted: (_) => save(),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final d in [-0.5, -0.1, 0.1, 0.5])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: EdgeInsets.zero,
                          ),
                          onPressed: () => bump(d),
                          child: Text('${d > 0 ? '+' : '−'}${d.abs()}'),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () async {
                  final p = await showDatePicker(
                    context: ctx,
                    initialDate: date,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now(),
                  );
                  if (p != null) set(() => date = dateOnly(p));
                },
                icon: const Icon(Icons.event),
                label: Text(
                  dateOnly(DateTime.now()) == date
                      ? tr('Today')
                      : df('EEE, d MMM yyyy').format(date),
                ),
              ),
            ],
          ),
          actions: [
            if (edit != null)
              TextButton(
                onPressed: () {
                  st.deleteBodyWeight(edit.date);
                  Navigator.pop(ctx);
                },
                child: Text(tr('Delete')),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel'), style: TextStyle(color: C.text2)),
            ),
            FilledButton(onPressed: save, child: Text(tr('Save'))),
          ],
        );
      },
    ),
  );
}

enum _Range { m1, m3, m6, y1, all }

class BodyWeightScreen extends StatefulWidget {
  const BodyWeightScreen({super.key});
  @override
  State<BodyWeightScreen> createState() => _BodyWeightScreenState();
}

class _BodyWeightScreenState extends State<BodyWeightScreen> {
  _Range _r = _Range.m3;

  @override
  Widget build(BuildContext context) {
    final st = AppStore.instance;
    final all = [for (final e in st.bodyWeights) TrendPoint(e.date, e.kg)];
    final avgAll = movingAverage(all);
    final now = dateOnly(DateTime.now());
    final from = switch (_r) {
      _Range.m1 => now.subtract(const Duration(days: 30)),
      _Range.m3 => now.subtract(const Duration(days: 91)),
      _Range.m6 => now.subtract(const Duration(days: 182)),
      _Range.y1 => now.subtract(const Duration(days: 365)),
      _Range.all => DateTime(1900),
    };
    final raw = all.where((p) => !p.date.isBefore(from)).toList();
    final avg = avgAll.where((p) => !p.date.isBefore(from)).toList();

    final cur = st.bodyWeights.isEmpty ? null : st.bodyWeights.last;
    final avg7 = avgAll.isEmpty ? null : avgAll.last.value;
    double? change30;
    if (avgAll.length >= 2) {
      final t = now.subtract(const Duration(days: 30));
      final old = avgAll.lastWhere(
        (p) => !p.date.isAfter(t),
        orElse: () => avgAll.first,
      );
      change30 = avgAll.last.value - old.value;
    }
    final inRange = raw.map((e) => e.value);
    final minV = inRange.isEmpty
        ? null
        : inRange.reduce((a, b) => a < b ? a : b);
    final maxV = inRange.isEmpty
        ? null
        : inRange.reduce((a, b) => a > b ? a : b);
    final today = st.todayWeight;

    return Scaffold(
      appBar: AppBar(title: Text(tr('BODY WEIGHT'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.red,
        foregroundColor: Colors.white,
        onPressed: () => logBodyWeight(context),
        icon: const Icon(Icons.add),
        label: Text(today == null ? tr('Log today') : tr('Log weight')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
        children: [
          HintCard(
            id: Hints.body,
            icon: Icons.monitor_weight_outlined,
            title: tr('Body'),
            text: tr(
              'Weigh in every morning, same conditions. Daily numbers jump around, so watch the 7-day average line. Turn on the reminder in Settings.',
            ),
          ),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2A0402), Color(0xFF0E0E0E)],
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        today != null ? tr('TODAY') : tr('LATEST'),
                        style: const TextStyle(
                          color: C.text2,
                          fontSize: 12,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            cur == null ? '–' : fmtKg(cur.kg),
                            style: disp(72, spacing: 0),
                          ),
                          const SizedBox(width: 6),
                          Text(tr('kg'), style: disp(26, color: C.text2)),
                        ],
                      ),
                      if (cur != null)
                        Text(
                          df('EEE, d MMM').format(cur.date),
                          style: const TextStyle(color: C.text3),
                        ),
                    ],
                  ),
                ),
                if (today == null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: C.redDim,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      tr('Not logged\ntoday'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: C.redHi,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  tr('7-day avg'),
                  avg7 == null ? '–' : avg7.toStringAsFixed(1),
                  unit: tr('kg'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: StatTile(
                  tr('30-day change'),
                  change30 == null
                      ? '–'
                      : '${change30 >= 0 ? '+' : '−'}${change30.abs().toStringAsFixed(1)}',
                  unit: tr('kg'),
                ),
              ),
            ],
          ),
          ..._healthTiles(st),
          SectionTitle(tr('Trend')),
          SegmentedButton<_Range>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: _Range.m1, label: Text(tr('1M'))),
              ButtonSegment(value: _Range.m3, label: Text(tr('3M'))),
              ButtonSegment(value: _Range.m6, label: Text(tr('6M'))),
              ButtonSegment(value: _Range.y1, label: Text(tr('1Y'))),
              ButtonSegment(value: _Range.all, label: Text(tr('All'))),
            ],
            selected: {_r},
            onSelectionChanged: (s) => setState(() => _r = s.first),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(4, 16, 16, 8),
            decoration: BoxDecoration(
              color: C.card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                TrendChart(raw: raw, trend: avg, height: 240),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _Legend(color: Color(0xFF8A8A8A), text: tr('Daily')),
                    SizedBox(width: 18),
                    _Legend(color: C.red, text: tr('7-day average')),
                  ],
                ),
              ],
            ),
          ),
          if (minV != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: StatTile(tr('Min'), fmtKg(minV), unit: tr('kg')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatTile(tr('Max'), fmtKg(maxV), unit: tr('kg')),
                ),
                const SizedBox(width: 10),
                Expanded(child: StatTile(tr('Entries'), '${raw.length}')),
              ],
            ),
          ],
          if (!st.settings.reminderOn) ...[
            const SizedBox(height: 12),
            Material(
              color: C.card,
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                leading: const Icon(
                  Icons.notifications_active_outlined,
                  color: C.red,
                ),
                title: Text(tr('Daily weigh-in reminder')),
                subtitle: Text(
                  tr('Get a push every morning'),
                  style: TextStyle(color: C.text3),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setupReminder(context),
              ),
            ),
          ],
          if (st.bodyWeights.isNotEmpty) ...[
            SectionTitle(tr('Log')),
            for (final e in st.bodyWeights.reversed.take(60))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text('${fmtKg(e.kg)} ${tr('kg')}', style: disp(22)),
                subtitle: Text(
                  df('EEEE, d MMM yyyy').format(e.date),
                  style: const TextStyle(color: C.text3),
                ),
                trailing: const Icon(
                  Icons.edit_outlined,
                  size: 18,
                  color: C.text3,
                ),
                onTap: () => logBodyWeight(context, edit: e),
              ),
          ],
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String text;
  const _Legend({required this.color, required this.text});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(width: 14, height: 3, color: color),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(color: C.text3, fontSize: 12)),
    ],
  );
}

/// Turns the reminder on and asks for the time.
Future<void> setupReminder(BuildContext context) async {
  final st = AppStore.instance;
  final t = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(
      hour: st.settings.reminderHour,
      minute: st.settings.reminderMinute,
    ),
    helpText: tr('Daily weigh-in reminder'),
  );
  if (t == null) return;
  final ok = await Reminders.requestPermission();
  if (!ok) {
    if (context.mounted) {
      toast(
        context,
        tr('Notifications are blocked. Allow them in Android settings.'),
      );
    }
    return;
  }
  st.settings
    ..reminderOn = true
    ..reminderHour = t.hour
    ..reminderMinute = t.minute;
  st.changed();
  try {
    await Reminders.schedule(t.hour, t.minute);
    if (context.mounted) {
      toast(context, tr('Reminder set for {0} every day', [t.format(context)]));
    }
  } catch (e) {
    if (context.mounted)
      toast(context, tr('Could not schedule reminder: {0}', [e]));
  }
}

/// Last night's sleep, today's steps and resting heart rate from Health
/// Connect, when there is any.
List<Widget> _healthTiles(AppStore st) {
  final today = dateKey(DateTime.now());
  final yesterday = dateKey(DateTime.now().subtract(const Duration(days: 1)));
  SleepNight? night;
  for (final n in st.sleeps.values) {
    if (n.inBedMin < 180) continue; // naps
    if (night == null || n.end.isAfter(night.end)) night = n;
  }
  if (night != null &&
      dateKey(night.day) != today &&
      dateKey(night.day) != yesterday) {
    night = null;
  }
  final d = st.healthDays[today];
  final steps = d?.v['steps'];
  double? rhr;
  for (final k in [today, yesterday]) {
    rhr ??= st.healthDays[k]?.v['resting_hr'];
  }
  final tiles = <Widget>[
    if (night != null)
      StatTile(
        tr('Sleep'),
        '${night.sleepMin ~/ 60}:${(night.sleepMin % 60).toString().padLeft(2, '0')}',
        unit: tr('h'),
      ),
    if (steps != null)
      StatTile(
        tr('Steps'),
        NumberFormat.decimalPattern(dateLocale).format(steps.round()),
      ),
    if (rhr != null)
      StatTile(tr('Resting HR'), '${rhr.round()}', unit: tr('bpm')),
  ];
  if (tiles.isEmpty) return const [];
  return [
    SectionTitle(tr('Today')),
    Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: tiles[i]),
        ],
      ],
    ),
  ];
}
