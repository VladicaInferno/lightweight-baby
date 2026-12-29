import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:health/health.dart';

import '../food/meal.dart';
import '../models.dart';
import '../store.dart';
import 'health_reader.dart';
import 'watch_match.dart';
import '../l10n.dart';

/// Reads workouts (calories, heart rate) that watch apps such as Mi Fitness
/// write to Android Health Connect (Apple Health / HealthKit on iOS), and
/// links them to the app's workouts. Since v1.5 it also reads sleep, steps,
/// distance, heart, body and food data for the Google Drive export.
/// Read-only: the app never writes there.
///
/// On iOS a sideloaded build (AltStore / SideStore with a free Apple ID) may
/// be signed without the HealthKit entitlement; then [connect] fails with a
/// clear message and the user keeps entering duration / calories by hand.
class HealthSync extends ChangeNotifier with WidgetsBindingObserver {
  HealthSync._();
  static final HealthSync instance = HealthSync._();

  static List<HealthDataType> get _types => [
    HealthDataType.WORKOUT,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    // HealthKit has no "total calories" type (it is active + basal).
    if (!Platform.isIOS) HealthDataType.TOTAL_CALORIES_BURNED,
    HealthDataType.HEART_RATE,
    HealthDataType.STEPS,
    HealthDataType.BASAL_ENERGY_BURNED,
    // v1.5: sleep, distance, heart, body, water, food (for the Drive export)
    ...HealthReader.extraTypes,
  ];
  static List<HealthDataAccess> get _read => [
    for (final _ in _types) HealthDataAccess.READ,
  ];

  /// Name of the phone's health store, for UI texts.
  static String get healthName =>
      Platform.isIOS ? 'Apple Health' : 'Health Connect';

  /// How to get watch data into [healthName].
  static String get watchAppHint => Platform.isIOS
      ? tr(
          'In Mi Fitness (or your watch app): Profile → Apple Health → turn on sync.',
        )
      : tr(
          'In Mi Fitness: Profile → Health Connect (or Third-party data) → turn on sync.',
        );

  final Health _h = Health();
  bool _configured = false;
  bool _started = false;
  Timer? _timer;

  bool busy = false;

  /// Steps / resting energy permission (added in v1.3) not granted yet.
  bool energyPermMissing = false;

  /// Sleep, nutrition and the other v1.5 types are not all allowed yet.
  bool morePermMissing = false;

  /// When sleep, steps, body and food data were last read.
  DateTime? lastHealthRead;
  DateTime? lastEnergySync;
  HealthConnectSdkStatus? sdkStatus;
  String? lastError;
  DateTime? lastSync;

  /// Watch workouts of the last [days] days, newest first.
  List<WatchWorkout> recent = [];

  /// The raw active-calorie records behind each watch workout, by workout id
  /// (with the workout's start). Exported so a number that differs from the
  /// watch can be traced; not stored on the phone.
  final Map<String, (DateTime, List<KcalRecord>)> kcalRecords = {};

  bool get enabled => AppStore.instance.settings.healthConnect;
  bool get supported => Platform.isAndroid || Platform.isIOS;

  List<WatchWorkout> get unlinkedStrength =>
      unlinked(AppStore.instance, recent).where((w) => w.isStrength).toList();

  Future<void> _ensure() async {
    if (_configured) return;
    await _h.configure();
    _configured = true;
  }

  /// Called once after the store has loaded.
  Future<void> start() async {
    if (!supported || _started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    if (enabled) await sync();
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (enabled &&
          (lastSync == null ||
              DateTime.now().difference(lastSync!) >
                  const Duration(minutes: 2))) {
        sync();
      }
      _schedule();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  /// While the app is open, check every 5 minutes when a workout of the last
  /// day is not linked yet (the watch usually syncs a few minutes after the
  /// workout ends).
  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (!enabled || busy) return;
      final since = DateTime.now().subtract(const Duration(hours: 24));
      final waiting = AppStore.instance.sessions.any(
        (s) =>
            s.start.isAfter(since) &&
            (s.watchId == null ||
                s.avgHr == null ||
                (s.kcalSrc != KcalSrc.watch && s.kcalSrc != KcalSrc.manual)),
      );
      if (waiting) sync();
    });
  }

  /// Asks for Health Connect read access. Returns an error text or null.
  Future<String?> connect() async {
    if (!supported)
      return tr('{0} is not supported on this device', [healthName]);
    try {
      await _ensure();
      if (Platform.isIOS) {
        bool ok;
        try {
          ok = await _h.requestAuthorization(_types, permissions: _read);
        } catch (e) {
          debugPrint('HealthKit: $e');
          ok = false;
        }
        if (!ok) return tr(_iosUnavailable);
      } else {
        sdkStatus = await _h.getHealthConnectSdkStatus();
        if (sdkStatus ==
            HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired) {
          await _h.installHealthConnect();
          return tr('Install or update Health Connect, then try again');
        }
        if (sdkStatus != HealthConnectSdkStatus.sdkAvailable) {
          return tr('Health Connect is not available on this phone');
        }
        final all = await _h.requestAuthorization(_types, permissions: _read);
        // Some types may be left off on purpose: only workouts are required.
        final ok =
            all ||
            await _h.hasPermissions(
                  [HealthDataType.WORKOUT],
                  permissions: [HealthDataAccess.READ],
                ) ==
                true;
        if (!ok) {
          return tr(
            'Permission not granted. Allow "Exercise", "Heart rate", calories, sleep and the other data for Lightweight Baby in Health Connect',
          );
        }
        // Older than 30 days needs one more permission (optional).
        try {
          if (await _h.isHealthDataHistoryAvailable() &&
              !await _h.isHealthDataHistoryAuthorized()) {
            await _h.requestHealthDataHistoryAuthorization();
          }
        } catch (e) {
          debugPrint('History permission: $e');
        }
      }
      AppStore.instance.settings.healthConnect = true;
      AppStore.instance.changed();
      if (!_started) {
        _started = true;
        WidgetsBinding.instance.addObserver(this);
        _schedule();
      }
      return await sync(days: 60);
    } catch (e) {
      return tr('{0}: {1}', [healthName, e]);
    } finally {
      notifyListeners();
    }
  }

  static const _iosUnavailable =
      'Apple Health is not available in this install. Apps installed with '
      'AltStore / SideStore and a free Apple ID often cannot use HealthKit. '
      'Enter duration and calories by hand after the workout.';

  void disconnect() {
    AppStore.instance.settings.healthConnect = false;
    AppStore.instance.changed();
    recent = [];
    notifyListeners();
  }

  Future<void> openHealthConnect() async {
    // The Health Connect settings screen, where permissions can be changed.
    try {
      await _ensure();
      await _h.requestAuthorization(_types, permissions: _read);
    } catch (_) {}
  }

  /// Reads recent watch workouts and links them. Returns an error text or null.
  Future<String?> sync({int days = 30}) async {
    if (!supported || !enabled) return null;
    if (busy) return null;
    busy = true;
    notifyListeners();
    try {
      await _ensure();
      final granted = await _h.hasPermissions(
        [HealthDataType.WORKOUT],
        permissions: [HealthDataAccess.READ],
      );
      // iOS never tells whether read access was granted (null): just read,
      // a refused type simply returns nothing.
      if (Platform.isIOS ? granted == false : granted != true) {
        lastError = tr('No access to {0}. Tap "Permissions"', [healthName]);
        return lastError;
      }
      final now = DateTime.now();
      recent = await readWorkouts(now.subtract(Duration(days: days)), now);
      linkWatchWorkouts(AppStore.instance, recent);
      HealthReader.keepWorkouts(AppStore.instance, recent);
      await syncEnergy(days: 14, inner: true);
      await _readMore(days: days > 14 ? days : 14);
      lastSync = now;
      lastError = null;
      return null;
    } catch (e) {
      lastError = tr('Sync failed: {0}', [e]);
      debugPrint(lastError);
      return lastError;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Reads sleep, steps, distance, heart, body, water and other apps' food
  /// for the Drive export. Types the user did not allow are skipped.
  Future<void> _readMore({int days = 14}) async {
    try {
      final extra = HealthReader.extraTypes;
      final ok = await _h.hasPermissions(
        extra,
        permissions: [for (final _ in extra) HealthDataAccess.READ],
      );
      morePermMissing = Platform.isIOS ? ok == false : ok != true;
      await HealthReader(_h).readAll(AppStore.instance, days: days);
      lastHealthRead = DateTime.now();
    } catch (e) {
      debugPrint('health read: $e');
    }
  }

  /// Reads calories burned, steps and resting energy per day for the food
  /// tab. Returns an error text or null.
  Future<String?> syncEnergy({int days = 14, bool inner = false}) async {
    if (!supported || !enabled) return null;
    if (!inner && busy) return null;
    try {
      await _ensure();
      final ok = await _h.hasPermissions(
        const [
          HealthDataType.ACTIVE_ENERGY_BURNED,
          HealthDataType.STEPS,
          HealthDataType.BASAL_ENERGY_BURNED,
        ],
        permissions: const [
          HealthDataAccess.READ,
          HealthDataAccess.READ,
          HealthDataAccess.READ,
        ],
      );
      energyPermMissing = Platform.isIOS ? ok == false : ok != true;
      final list = await readDayEnergy(days);
      AppStore.instance.putDayEnergy(list);
      lastEnergySync = DateTime.now();
      return null;
    } catch (e) {
      debugPrint('energy sync: $e');
      return tr('{0}: {1}', [healthName, e]);
    } finally {
      if (!inner) notifyListeners();
    }
  }

  Future<List<DayEnergy>> readDayEnergy(int days) async {
    final now = DateTime.now();
    final today = dateOnly(now);
    final from = today.subtract(Duration(days: days - 1));

    // kcal records grouped by day, then by the app that wrote them. Only one
    // app per day is used (the one with the most), so the phone and the watch
    // are not counted twice.
    Future<(Map<String, int>, Map<String, String>)> perDay(
      HealthDataType t,
    ) async {
      final out = <String, int>{};
      final src = <String, String>{};
      List<HealthDataPoint> pts;
      try {
        pts = await _h.getHealthDataFromTypes(
          types: [t],
          startTime: from,
          endTime: now,
        );
      } catch (e) {
        debugPrint('$t: $e');
        return (out, src);
      }
      final by = <String, Map<String, double>>{};
      final seen = <String>{};
      for (final p in pts) {
        if (!seen.add(p.uuid)) continue;
        final v = p.value;
        if (v is! NumericHealthValue) continue;
        final k = dateKey(p.dateFrom);
        final m = by.putIfAbsent(k, () => {});
        m[p.sourceName] = (m[p.sourceName] ?? 0) + v.numericValue.toDouble();
      }
      by.forEach((k, m) {
        final best = m.entries.reduce((a, b) => a.value >= b.value ? a : b);
        if (best.value > 0) {
          out[k] = best.value.round();
          src[k] = best.key;
        }
      });
      return (out, src);
    }

    final (active, activeSrc) = await perDay(
      HealthDataType.ACTIVE_ENERGY_BURNED,
    );
    Map<String, int> total;
    Map<String, String> totalSrc;
    if (Platform.isIOS) {
      // HealthKit: total = active + resting energy of the day.
      final (basal, basalSrc) = await perDay(
        HealthDataType.BASAL_ENERGY_BURNED,
      );
      total = {for (final k in basal.keys) k: basal[k]! + (active[k] ?? 0)};
      totalSrc = basalSrc;
    } else {
      (total, totalSrc) = await perDay(HealthDataType.TOTAL_CALORIES_BURNED);
    }

    int? bmr;
    try {
      final pts = await _h.getHealthDataFromTypes(
        types: const [HealthDataType.BASAL_ENERGY_BURNED],
        startTime: today.subtract(const Duration(days: 120)),
        endTime: now,
      );
      pts.sort((a, b) => a.dateFrom.compareTo(b.dateFrom));
      for (final p in pts) {
        final v = p.value;
        if (v is NumericHealthValue && v.numericValue > 500) {
          bmr = v.numericValue.round();
        }
      }
    } catch (e) {
      debugPrint('bmr: $e');
    }

    final out = <DayEnergy>[];
    for (var d = from; !d.isAfter(today); d = d.add(const Duration(days: 1))) {
      final day = dateOnly(d);
      final k = dateKey(day);
      int? steps;
      try {
        final n = await _h.getTotalStepsInInterval(
          day,
          day == today ? now : day.add(const Duration(days: 1)),
        );
        if (n > 0) steps = n;
      } catch (e) {
        debugPrint('steps: $e');
      }
      out.add(
        DayEnergy(
          date: day,
          activeKcal: active[k],
          totalKcal: total[k],
          steps: steps,
          bmrKcal: bmr,
          source: activeSrc[k] ?? totalSrc[k],
        ),
      );
    }
    return out;
  }

  /// The watch workout that overlaps [start]..[end] most, reading fresh data.
  Future<WatchWorkout?> findFor(DateTime start, DateTime end) async {
    if (!supported || !enabled) return null;
    try {
      await _ensure();
      final ws = await readWorkouts(
        start.subtract(const Duration(hours: 3)),
        DateTime.now(),
      );
      WatchWorkout? best;
      var bestO = Duration.zero;
      for (final w in ws) {
        final o = overlap(start, end, w.start, w.end);
        if (o > bestO) {
          best = w;
          bestO = o;
        }
      }
      return best;
    } catch (e) {
      debugPrint('findFor: $e');
      return null;
    }
  }

  Future<List<WatchWorkout>> readWorkouts(DateTime from, DateTime to) async {
    final points = await _h.getHealthDataFromTypes(
      types: const [HealthDataType.WORKOUT],
      startTime: from,
      endTime: to,
    );
    final out = <WatchWorkout>[];
    final seen = <String>{};
    for (final p in points) {
      if (!seen.add(p.uuid)) continue;
      final v = p.value;
      if (v is! WorkoutHealthValue) continue;
      out.add(await _details(p, v));
    }
    out.sort((a, b) => b.start.compareTo(a.start));
    return out;
  }

  Future<WatchWorkout> _details(HealthDataPoint p, WorkoutHealthValue v) async {
    final start = p.dateFrom, end = p.dateTo;
    final src = p.sourceName;

    double? sumOf(List<HealthDataPoint> list, {bool keep = false}) {
      // Only the workout app's own records when it wrote any (other apps,
      // e.g. the phone, can record the same calories again).
      final own = list.where((e) => e.sourceName == src).toList();
      final use = own.isNotEmpty ? own : list;
      if (use.isEmpty) return null;
      final seen = <String>{};
      final recs = [
        for (final e in use)
          if (e.value is NumericHealthValue && seen.add(e.uuid))
            KcalRecord(
              e.dateFrom,
              e.dateTo,
              (e.value as NumericHealthValue).numericValue.toDouble(),
              e.sourceName,
            ),
      ];
      if (keep) kcalRecords[p.uuid] = (start, recs);
      return workoutKcal(start, end, recs);
    }

    int? active, total, avg, max;
    try {
      final kcal = await _h.getHealthDataFromTypes(
        types: const [HealthDataType.ACTIVE_ENERGY_BURNED],
        startTime: start,
        endTime: end,
      );
      final s = sumOf(kcal, keep: true);
      if (s != null && s > 0) active = s.round();
    } catch (e) {
      debugPrint('active kcal: $e');
    }
    total = v.totalEnergyBurned;
    if ((total == null || total == 0) && !Platform.isIOS) {
      try {
        final kcal = await _h.getHealthDataFromTypes(
          types: const [HealthDataType.TOTAL_CALORIES_BURNED],
          startTime: start,
          endTime: end,
        );
        final s = sumOf(kcal);
        if (s != null && s > 0) total = s.round();
      } catch (e) {
        debugPrint('total kcal: $e');
      }
    }
    try {
      // A heart rate series can start before the workout: read from earlier
      // and keep the samples inside it.
      final hr = await _h.getHealthDataFromTypes(
        types: const [HealthDataType.HEART_RATE],
        startTime: start.subtract(const Duration(hours: 2)),
        endTime: end,
      );
      final inside = hr.where(
        (e) => !e.dateFrom.isBefore(start) && !e.dateFrom.isAfter(end),
      );
      final own = inside.where((e) => e.sourceName == src).toList();
      final use = own.isNotEmpty ? own : inside.toList();
      final bpm = [
        for (final e in use)
          if (e.value is NumericHealthValue)
            (e.value as NumericHealthValue).numericValue.toDouble(),
      ].where((b) => b > 20 && b < 250).toList();
      if (bpm.isNotEmpty) {
        avg = (bpm.reduce((a, b) => a + b) / bpm.length).round();
        max = bpm.reduce((a, b) => a > b ? a : b).round();
      }
    } catch (e) {
      debugPrint('heart rate: $e');
    }
    return WatchWorkout(
      id: p.uuid,
      start: start,
      end: end,
      type: v.workoutActivityType.name,
      source: src,
      activeKcal: active,
      totalKcal: total,
      avgHr: avg,
      maxHr: max,
    );
  }
}
