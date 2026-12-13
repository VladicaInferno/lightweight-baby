import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../models.dart';
import '../store.dart';
import 'health_data.dart';
import 'watch_match.dart';

/// Reads the rest of Health Connect (sleep, steps, distance, heart, body,
/// water, food from other apps) into the store for the Drive export.
///
/// Every type is read on its own: a type the user did not allow (or this
/// phone does not have) is skipped without failing the others.
class HealthReader {
  HealthReader(this._h);
  final Health _h;

  /// Types read for the daily summary, sleep and food, in addition to the
  /// workout / calorie types HealthSync already asks for.
  static List<HealthDataType> get extraTypes => [
    HealthDataType.SLEEP_SESSION,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_REM,
    HealthDataType.SLEEP_AWAKE,
    HealthDataType.DISTANCE_DELTA,
    HealthDataType.FLIGHTS_CLIMBED,
    HealthDataType.RESTING_HEART_RATE,
    HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
    HealthDataType.BLOOD_OXYGEN,
    HealthDataType.RESPIRATORY_RATE,
    HealthDataType.WEIGHT,
    HealthDataType.BODY_FAT_PERCENTAGE,
    HealthDataType.WATER,
    HealthDataType.NUTRITION,
  ].where(Health().isDataTypeAvailable).toList();

  /// Reads the last [days] days and merges them into [st]. Returns the number
  /// of types that could not be read (no permission, not on this phone).
  Future<int> readAll(AppStore st, {int days = 14}) async {
    final now = DateTime.now();
    final today = dateOnly(now);
    final from = today.subtract(Duration(days: days - 1));
    final before = _fingerprint(st);
    var failed = 0;

    final dayVals = <String, Map<String, double>>{};
    final daySrc = <String, Set<String>>{};
    void put(DateTime d, String key, double? v, [String src = '']) {
      if (v == null || v.isNaN) return;
      final k = dateKey(d);
      dayVals.putIfAbsent(k, () => {})[key] = v;
      if (src.isNotEmpty) {
        daySrc.putIfAbsent(k, () => {}).addAll(src.split(', '));
      }
    }

    // ---- sums per day (Health Connect aggregates: no double counting)
    Future<void> daily(HealthDataType t, String key, double f) async {
      if (!_h.isDataTypeAvailable(t)) return;
      try {
        final pts = await _h.getHealthIntervalDataFromTypes(
          types: [t],
          startDate: from,
          endDate: now,
          interval: 86400,
        );
        for (final p in pts) {
          final v = p.value;
          if (v is NumericHealthValue) {
            put(p.dateFrom, key, v.numericValue.toDouble() * f, p.sourceName);
          }
        }
      } catch (e) {
        failed++;
        debugPrint('HC $t: $e');
      }
    }

    await daily(HealthDataType.STEPS, 'steps', 1);
    await daily(HealthDataType.DISTANCE_DELTA, 'distance_km', 0.001);
    await daily(HealthDataType.ACTIVE_ENERGY_BURNED, 'active_kcal', 1);
    if (!Platform.isIOS) {
      await daily(HealthDataType.TOTAL_CALORIES_BURNED, 'total_kcal', 1);
    }
    await daily(HealthDataType.HEART_RATE, 'avg_hr', 1);
    await daily(HealthDataType.WATER, 'water_l', 1);

    // ---- per-day averages of single readings
    Future<List<HealthDataPoint>> raw(HealthDataType t) async {
      if (!_h.isDataTypeAvailable(t)) return const [];
      try {
        return await _h.getHealthDataFromTypes(
          types: [t],
          startTime: from,
          endTime: now,
        );
      } catch (e) {
        failed++;
        debugPrint('HC $t: $e');
        return const [];
      }
    }

    Future<void> avg(
      HealthDataType t,
      String key, {
      bool sum = false,
      bool last = false,
      double Function(double)? map,
    }) async {
      final pts = await raw(t);
      final by = <String, List<(DateTime, double)>>{};
      final src = <String, String>{};
      final seen = <String>{};
      for (final p in pts) {
        final v = p.value;
        if (v is! NumericHealthValue) continue;
        if (!seen.add('${p.uuid}|${p.dateFrom.millisecondsSinceEpoch}')) {
          continue;
        }
        var x = v.numericValue.toDouble();
        if (map != null) x = map(x);
        final k = dateKey(p.dateFrom);
        by.putIfAbsent(k, () => []).add((p.dateFrom, x));
        src[k] = p.sourceName;
      }
      by.forEach((k, l) {
        l.sort((a, b) => a.$1.compareTo(b.$1));
        final xs = l.map((e) => e.$2).toList();
        final v = last
            ? xs.last
            : sum
            ? xs.reduce((a, b) => a + b)
            : xs.reduce((a, b) => a + b) / xs.length;
        put(DateTime.parse(k), key, v, src[k] ?? '');
      });
    }

    await avg(HealthDataType.FLIGHTS_CLIMBED, 'floors', sum: true);
    await avg(HealthDataType.BASAL_ENERGY_BURNED, 'resting_kcal', sum: true);
    await avg(HealthDataType.RESTING_HEART_RATE, 'resting_hr');
    await avg(HealthDataType.HEART_RATE_VARIABILITY_RMSSD, 'hrv_rmssd_ms');
    // Some apps write 0–1, others 0–100.
    await avg(
      HealthDataType.BLOOD_OXYGEN,
      'spo2_pct',
      map: (x) => x <= 1 ? x * 100 : x,
    );
    await avg(HealthDataType.RESPIRATORY_RATE, 'respiratory_rate');
    await avg(HealthDataType.WEIGHT, 'weight_kg', last: true);
    await avg(
      HealthDataType.BODY_FAT_PERCENTAGE,
      'body_fat_pct',
      last: true,
      map: (x) => x <= 1 ? x * 100 : x,
    );

    // ---- sleep sessions with their stages
    final sleepFrom = from.subtract(const Duration(hours: 18));
    Future<List<HealthDataPoint>> sleepPts(HealthDataType t) async {
      if (!_h.isDataTypeAvailable(t)) return const [];
      try {
        return await _h.getHealthDataFromTypes(
          types: [t],
          startTime: sleepFrom,
          endTime: now,
        );
      } catch (e) {
        failed++;
        debugPrint('HC $t: $e');
        return const [];
      }
    }

    final sessions = await sleepPts(HealthDataType.SLEEP_SESSION);
    if (sessions.isNotEmpty) {
      final stages = <HealthDataType, List<HealthDataPoint>>{
        for (final t in const [
          HealthDataType.SLEEP_DEEP,
          HealthDataType.SLEEP_LIGHT,
          HealthDataType.SLEEP_REM,
          HealthDataType.SLEEP_AWAKE,
          HealthDataType.SLEEP_ASLEEP,
        ])
          t: await sleepPts(t),
      };
      final seen = <String>{};
      for (final s in sessions) {
        if (!seen.add(s.uuid)) continue;
        int? mins(HealthDataType t) {
          var ms = 0;
          for (final p in stages[t]!) {
            if (p.sourceName != s.sourceName) continue;
            if (p.dateFrom.isBefore(s.dateFrom) || p.dateTo.isAfter(s.dateTo)) {
              continue;
            }
            ms += p.dateTo.difference(p.dateFrom).inMilliseconds;
          }
          return ms == 0 ? null : (ms / 60000).round();
        }

        final n = SleepNight(
          id: s.uuid,
          start: s.dateFrom,
          end: s.dateTo,
          deepMin: mins(HealthDataType.SLEEP_DEEP),
          lightMin: mins(HealthDataType.SLEEP_LIGHT),
          remMin: mins(HealthDataType.SLEEP_REM),
          awakeMin: mins(HealthDataType.SLEEP_AWAKE),
          asleepMin: mins(HealthDataType.SLEEP_ASLEEP),
          source: s.sourceName,
        );
        if (n.inBedMin > 0) st.sleeps[n.id] = n;
      }
    }

    // ---- food logged by other apps
    for (final p in await raw(HealthDataType.NUTRITION)) {
      final v = p.value;
      if (v is! NutritionHealthValue) continue;
      st.hcFoods[p.uuid] = HcFood(
        id: p.uuid,
        time: p.dateFrom,
        name: v.name ?? '',
        meal: (v.mealType ?? '').toLowerCase(),
        kcal: v.calories,
        protein: v.protein,
        fat: v.fat,
        carbs: v.carbs,
        source: p.sourceName,
      );
    }

    // ---- derived per-day values from stored records
    for (var d = from; !d.isAfter(today); d = d.add(const Duration(days: 1))) {
      final day = dateOnly(d);
      final k = dateKey(day);
      final nights = st.sleeps.values.where((n) => dateKey(n.day) == k);
      if (nights.isNotEmpty) {
        put(day, 'sleep_min', _sum(nights.map((n) => n.sleepMin.toDouble())));
      }
      final ws = st.hcWorkouts.values.where((w) => dateKey(w.start) == k);
      if (ws.isNotEmpty) {
        put(day, 'exercise_min', _sum(ws.map((w) => w.durationMin.toDouble())));
      }
      final foods = st.hcFoods.values.where((f) => dateKey(f.time) == k);
      if (foods.isNotEmpty) {
        put(day, 'hc_food_kcal', _sum(foods.map((f) => f.kcal ?? 0)));
        put(day, 'hc_protein_g', _sum(foods.map((f) => f.protein ?? 0)));
        put(day, 'hc_fat_g', _sum(foods.map((f) => f.fat ?? 0)));
        put(day, 'hc_carbs_g', _sum(foods.map((f) => f.carbs ?? 0)));
      }
    }

    // A read day replaces the stored one (data can be corrected later).
    dayVals.forEach((k, v) {
      st.healthDays[k] = HealthDay(
        date: DateTime.parse(k),
        v: v,
        sources: (daySrc[k] ?? const <String>{})
            .map(appLabel)
            .toSet()
            .join('; '),
      );
    });

    if (_fingerprint(st) != before) st.changed();
    return failed;
  }

  /// Stores every watch workout (any sport) for the export.
  static void keepWorkouts(AppStore st, List<WatchWorkout> ws) {
    final before = _fingerprint(st);
    for (final w in ws) {
      st.hcWorkouts[w.id] = w;
    }
    if (_fingerprint(st) != before) st.changed();
  }

  static double _sum(Iterable<double> xs) => xs.fold(0.0, (a, b) => a + b);

  static int _fingerprint(AppStore st) => Object.hash(
    jsonEncode(st.healthDays.values.map((e) => e.toJson()).toList()),
    jsonEncode(st.sleeps.values.map((e) => e.toJson()).toList()),
    jsonEncode(st.hcWorkouts.values.map((e) => e.toJson()).toList()),
    jsonEncode(st.hcFoods.values.map((e) => e.toJson()).toList()),
  );
}
