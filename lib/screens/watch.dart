import 'package:material_ui/material_ui.dart';

import '../health/health_sync.dart';
import '../health/watch_match.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return tr('just now');
  if (d.inMinutes < 60) return tr('{0} min ago', [d.inMinutes]);
  if (d.inHours < 24) return tr('{0} h ago', [d.inHours]);
  return df('d MMM, HH:mm').format(t);
}

String watchSummary(WatchWorkout w) => [
  '${w.durationMin} ${tr('min')}',
  if (w.activeKcal != null) '${w.activeKcal} ${tr('kcal')}',
  if (w.totalKcal != null) tr('{0} total', [w.totalKcal]),
  if (w.avgHr != null) '♥ ${w.avgHr}',
  if (w.maxHr != null) tr('max {0}', [w.maxHr]),
].join(' · ');

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 20,
    height: 20,
    child: CircularProgressIndicator(strokeWidth: 2),
  );
}

/// Settings card: connect Health Connect, status, sync, watch workouts.
class HealthConnectCard extends StatelessWidget {
  const HealthConnectCard({super.key});

  @override
  Widget build(BuildContext context) {
    final hs = HealthSync.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([hs, AppStore.instance]),
      builder: (context, _) {
        final children = <Widget>[];
        if (!hs.enabled) {
          children.add(
            ListTile(
              leading: const Icon(Icons.watch),
              title: Text(tr('Connect {0}', [HealthSync.healthName])),
              subtitle: Text(
                tr(
                  'Calories, heart rate and time from your watch (Mi Fitness, Galaxy Watch, Pixel Watch…) are added to your workouts automatically. Sleep, steps, body and food data go to your Google Drive backup. Read only.',
                ),
                style: TextStyle(color: C.text3),
              ),
              trailing: hs.busy ? const _Spinner() : null,
              onTap: hs.busy
                  ? null
                  : () async {
                      final err = await hs.connect();
                      if (context.mounted) {
                        toast(
                          context,
                          err ??
                              tr('Connected. {0} watch workouts found', [
                                hs.recent.length,
                              ]),
                        );
                      }
                    },
            ),
          );
        } else {
          final unl = hs.unlinkedStrength.length;
          final status = hs.busy
              ? tr('Syncing…')
              : hs.lastError ??
                    (hs.lastSync != null
                        ? tr('Synced {0} · {1} watch workouts (30 d)', [
                            _ago(hs.lastSync!),
                            hs.recent.length,
                          ])
                        : tr('Not synced yet'));
          children.addAll([
            ListTile(
              leading: Icon(
                hs.lastError != null ? Icons.watch_off_outlined : Icons.watch,
                color: hs.lastError != null ? C.red : null,
              ),
              title: Text(tr('{0} connected', [HealthSync.healthName])),
              subtitle: Text(
                status,
                style: TextStyle(color: hs.lastError != null ? C.red : C.text3),
              ),
              trailing: hs.busy ? const _Spinner() : null,
            ),
            ListTile(
              leading: const Icon(Icons.sync),
              title: Text(tr('Sync now')),
              onTap: hs.busy
                  ? null
                  : () async {
                      final err = await hs.sync(days: 60);
                      if (context.mounted) {
                        toast(
                          context,
                          err ??
                              tr('{0} watch workouts checked', [
                                hs.recent.length,
                              ]),
                        );
                      }
                    },
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: Text(tr('Watch workouts')),
              subtitle: Text(
                unl == 0
                    ? tr('All strength workouts are linked')
                    : tr('{0} not linked to a workout – import or link', [unl]),
                style: TextStyle(color: unl == 0 ? C.text3 : C.red),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const WatchWorkoutsScreen()),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.bedtime_outlined),
              title: Text(tr('Sleep, steps, body & food')),
              subtitle: Text(
                AppStore.instance.healthDays.isEmpty &&
                        AppStore.instance.sleeps.isEmpty
                    ? tr('Nothing read yet. Tap "Sync now".')
                    : tr(
                        '{0} days · {1} sleep sessions · saved to the Google Drive backup',
                        [
                          AppStore.instance.healthDays.length,
                          AppStore.instance.sleeps.length,
                        ],
                      ),
                style: TextStyle(color: C.text3),
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.verified_user_outlined,
                color: hs.morePermMissing ? C.red : null,
              ),
              title: Text(
                hs.morePermMissing ? tr('Allow more data') : tr('Permissions'),
              ),
              subtitle: Text(
                hs.morePermMissing
                    ? tr(
                        'Sleep, distance, heart, body and food are not all allowed yet. Tap and allow all.',
                      )
                    : tr(
                        'Exercise, heart rate, calories, steps, sleep, body, water, food',
                      ),
                style: TextStyle(color: hs.morePermMissing ? C.red : C.text3),
              ),
              onTap: () async {
                final err = await hs.connect();
                if (err != null && context.mounted) toast(context, err);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: Text(tr('Turn off')),
              subtitle: Text(
                tr('Data already added to workouts stays'),
                style: TextStyle(color: C.text3),
              ),
              onTap: () async {
                if (await confirm(
                  context,
                  tr('Turn off {0}?', [HealthSync.healthName]),
                  tr(
                    'The app stops reading watch workouts. To remove the permission, open {0}.',
                    [HealthSync.healthName],
                  ),
                  ok: tr('Turn off'),
                )) {
                  hs.disconnect();
                }
              },
            ),
          ]);
        }
        return Material(
          color: C.card,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        );
      },
    );
  }
}

/// All watch workouts of the last 60 days with their link state.
class WatchWorkoutsScreen extends StatefulWidget {
  const WatchWorkoutsScreen({super.key});
  @override
  State<WatchWorkoutsScreen> createState() => _WatchWorkoutsScreenState();
}

class _WatchWorkoutsScreenState extends State<WatchWorkoutsScreen> {
  @override
  void initState() {
    super.initState();
    HealthSync.instance.sync(days: 60);
  }

  @override
  Widget build(BuildContext context) {
    final hs = HealthSync.instance;
    final st = AppStore.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('WATCH WORKOUTS'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([hs, st]),
        builder: (context, _) {
          if (hs.recent.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: hs.busy
                    ? const CircularProgressIndicator()
                    : Text(
                        hs.lastError ??
                            '${tr('No watch workouts in {0} yet.', [HealthSync.healthName])}'
                                '\n\n${HealthSync.watchAppHint}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: C.text2),
                      ),
              ),
            );
          }
          final linkedTo = {
            for (final s in st.sessions)
              if (s.watchId != null) s.watchId!: s,
          };
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(
                  tr(
                    'Workouts are linked by time automatically. A watch workout without an app workout can be imported (time, calories, heart rate; no sets) or linked by hand.',
                  ),
                  style: TextStyle(color: C.text3, fontSize: 12),
                ),
              ),
              for (final w in hs.recent) _tile(context, w, linkedTo[w.id]),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, WatchWorkout w, Session? s) {
    final st = AppStore.instance;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${df('EEE d MMM, HH:mm').format(w.start)} · ${trName(w.typeLabel)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                w.sourceLabel,
                style: const TextStyle(color: C.text3, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(watchSummary(w), style: const TextStyle(color: C.text2)),
          const SizedBox(height: 8),
          if (s != null)
            Row(
              children: [
                const Icon(Icons.link, color: C.green, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.fromWatch
                        ? tr('Imported as a workout')
                        : tr('Linked to {0}', [s.dayName]),
                    style: const TextStyle(color: C.green),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(tr('Import')),
                    onPressed: () {
                      importWatchWorkout(st, w);
                      toast(context, tr('Imported as a workout'));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.link, size: 18),
                    label: Text(tr('Link to…')),
                    onPressed: () async {
                      final target = await _pickSession(context, w);
                      if (target != null) {
                        linkByHand(st, target, w);
                        if (context.mounted) toast(context, tr('Linked'));
                      }
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<Session?> _pickSession(BuildContext context, WatchWorkout w) {
    final list = AppStore.instance.sessions.where((s) => !s.fromWatch).toList()
      ..sort(
        (a, b) => (a.start.difference(w.start).abs()).compareTo(
          b.start.difference(w.start).abs(),
        ),
      );
    return showModalBottomSheet<Session>(
      context: context,
      backgroundColor: C.card,
      builder: (ctx) => SafeArea(
        child: list.isEmpty
            ? Padding(
                padding: EdgeInsets.all(24),
                child: Text(tr('No workouts in the app yet')),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      tr('Link to which workout?'),
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  for (final s in list.take(12))
                    ListTile(
                      title: Text(trName(s.dayName)),
                      subtitle: Text(
                        df('EEE d MMM, HH:mm').format(s.start),
                        style: const TextStyle(color: C.text3),
                      ),
                      trailing: s.watchId != null
                          ? const Icon(Icons.watch, color: C.text3, size: 18)
                          : null,
                      onTap: () => Navigator.pop(ctx, s),
                    ),
                ],
              ),
      ),
    );
  }
}

/// On a workout's detail page: which watch workout it is linked to.
class WatchLinkTile extends StatelessWidget {
  final Session session;
  const WatchLinkTile({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final s = session;
    final hs = HealthSync.instance;
    if (s.watchId == null && !hs.enabled) return const SizedBox.shrink();
    final w = hs.recent.where((x) => x.id == s.watchId).firstOrNull;
    final text = s.watchId != null
        ? tr('From {0} via {1}', [
            w?.sourceLabel ??
                WatchWorkout(
                  id: '',
                  start: s.start,
                  end: s.start,
                  source: s.watchSource ?? '',
                ).sourceLabel,
          ])
        : tr('No watch workout linked yet');
    return Material(
      color: C.card,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        leading: Icon(
          s.watchId != null ? Icons.watch : Icons.watch_off_outlined,
          color: s.watchId != null ? C.red : C.text3,
        ),
        title: Text(text, style: const TextStyle(fontSize: 14)),
        trailing: s.watchId == null && hs.enabled
            ? TextButton(
                onPressed: () async {
                  final err = await hs.sync(days: 60);
                  if (context.mounted && err != null) toast(context, err);
                  if (context.mounted && s.watchId == null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const WatchWorkoutsScreen(),
                      ),
                    );
                  }
                },
                child: Text(tr('Find')),
              )
            : null,
      ),
    );
  }
}
