import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../health/health_sync.dart';
import '../health/watch_match.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return DateFormat('d MMM, HH:mm').format(t);
}

String watchSummary(WatchWorkout w) => [
  '${w.durationMin} min',
  if (w.activeKcal != null) '${w.activeKcal} kcal',
  if (w.totalKcal != null) '${w.totalKcal} total',
  if (w.avgHr != null) '♥ ${w.avgHr}',
  if (w.maxHr != null) 'max ${w.maxHr}',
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
              title: const Text('Connect Health Connect'),
              subtitle: const Text(
                'Calories, heart rate and time from your watch (Mi Fitness, Galaxy Watch, Pixel Watch…) are added to your workouts automatically. Read only.',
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
                              'Connected. ${hs.recent.length} watch workouts found',
                        );
                      }
                    },
            ),
          );
        } else {
          final unl = hs.unlinkedStrength.length;
          final status = hs.busy
              ? 'Syncing…'
              : hs.lastError ??
                    (hs.lastSync != null
                        ? 'Synced ${_ago(hs.lastSync!)} · ${hs.recent.length} watch workouts (30 d)'
                        : 'Not synced yet');
          children.addAll([
            ListTile(
              leading: Icon(
                hs.lastError != null ? Icons.watch_off_outlined : Icons.watch,
                color: hs.lastError != null ? C.red : null,
              ),
              title: const Text('Health Connect connected'),
              subtitle: Text(
                status,
                style: TextStyle(color: hs.lastError != null ? C.red : C.text3),
              ),
              trailing: hs.busy ? const _Spinner() : null,
            ),
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Sync now'),
              onTap: hs.busy
                  ? null
                  : () async {
                      final err = await hs.sync(days: 60);
                      if (context.mounted) {
                        toast(
                          context,
                          err ?? '${hs.recent.length} watch workouts checked',
                        );
                      }
                    },
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('Watch workouts'),
              subtitle: Text(
                unl == 0
                    ? 'All strength workouts are linked'
                    : '$unl not linked to a workout – import or link',
                style: TextStyle(color: unl == 0 ? C.text3 : C.red),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const WatchWorkoutsScreen()),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: const Text('Permissions'),
              subtitle: const Text(
                'Exercise, heart rate, active and total calories',
                style: TextStyle(color: C.text3),
              ),
              onTap: () async {
                final err = await hs.connect();
                if (err != null && context.mounted) toast(context, err);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: const Text('Turn off'),
              subtitle: const Text(
                'Data already added to workouts stays',
                style: TextStyle(color: C.text3),
              ),
              onTap: () async {
                if (await confirm(
                  context,
                  'Turn off Health Connect?',
                  'The app stops reading watch workouts. To remove the permission, open Health Connect.',
                  ok: 'Turn off',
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
      appBar: AppBar(title: const Text('WATCH WORKOUTS')),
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
                        hs.lastError ?? 'No watch workouts in Health Connect yet.\n\nIn Mi Fitness: Profile → Health Connect (or Third-party data) → turn on sync.',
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
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text(
                  'Workouts are linked by time automatically. A watch workout without an app workout can be imported (time, calories, heart rate; no sets) or linked by hand.',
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
                  '${DateFormat('EEE d MMM, HH:mm').format(w.start)} · ${w.typeLabel}',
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
                        ? 'Imported as a workout'
                        : 'Linked to ${s.dayName}',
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
                    label: const Text('Import'),
                    onPressed: () {
                      importWatchWorkout(st, w);
                      toast(context, 'Imported as a workout');
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.link, size: 18),
                    label: const Text('Link to…'),
                    onPressed: () async {
                      final target = await _pickSession(context, w);
                      if (target != null) {
                        linkByHand(st, target, w);
                        if (context.mounted) toast(context, 'Linked');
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
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No workouts in the app yet'),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Link to which workout?',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  for (final s in list.take(12))
                    ListTile(
                      title: Text(s.dayName),
                      subtitle: Text(
                        DateFormat('EEE d MMM, HH:mm').format(s.start),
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
        ? 'From ${w?.sourceLabel ?? WatchWorkout(id: '', start: s.start, end: s.start, source: s.watchSource ?? '').sourceLabel} via Health Connect'
        : 'No watch workout linked yet';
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
                child: const Text('Find'),
              )
            : null,
      ),
    );
  }
}
