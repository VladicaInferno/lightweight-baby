import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'theme.dart';
import 'l10n.dart';

class TrendPoint {
  final DateTime date;
  final double value;
  const TrendPoint(this.date, this.value);
}

/// Line chart over time. [raw] is drawn as dots + thin line, [trend]
/// (e.g. moving average) as the bold red line.
class TrendChart extends StatelessWidget {
  final List<TrendPoint> raw;
  final List<TrendPoint>? trend;
  final String unit;
  final double height;
  TrendChart({
    super.key,
    required this.raw,
    this.trend,
    this.unit = 'kg',
    this.height = 240,
  });

  static double _x(DateTime d) =>
      dateOnly(d).millisecondsSinceEpoch / Duration.millisecondsPerDay;

  @override
  Widget build(BuildContext context) {
    if (raw.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(tr('No data yet'), style: TextStyle(color: C.text3)),
        ),
      );
    }
    final all = [...raw, ...?trend];
    var minY = all.map((e) => e.value).reduce(math.min);
    var maxY = all.map((e) => e.value).reduce(math.max);
    final pad = math.max((maxY - minY) * 0.15, 1.0);
    minY = (minY - pad).floorToDouble();
    maxY = (maxY + pad).ceilToDouble();
    var minX = _x(raw.first.date);
    var maxX = _x(raw.last.date);
    if (maxX - minX < 1) {
      minX -= 1;
      maxX += 1;
    }
    final span = maxX - minX;
    final xInterval = math.max(1.0, (span / 4).roundToDouble());
    final fmt = span > 300 ? DateFormat('MMM yy') : DateFormat('d MMM');
    final hasTrend = trend != null && trend!.isNotEmpty;

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: minX,
          maxX: maxX,
          minY: minY,
          maxY: maxY,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: _niceInterval(maxY - minY),
            getDrawingHorizontalLine: (_) =>
                const FlLine(color: Color(0xFF1E1E1E), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                interval: _niceInterval(maxY - minY),
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(
                    fmtKg(v),
                    style: const TextStyle(color: C.text3, fontSize: 11),
                  ),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                interval: xInterval,
                getTitlesWidget: (v, meta) {
                  if (v == meta.max || v == meta.min) {
                    // avoid clipped edge labels
                    if (span > 2) return const SizedBox.shrink();
                  }
                  final d = DateTime.fromMillisecondsSinceEpoch(
                    (v * Duration.millisecondsPerDay).round(),
                  );
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      fmt.format(d),
                      style: const TextStyle(color: C.text3, fontSize: 11),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => C.cardHi,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (spots) => spots.map((s) {
                final d = DateTime.fromMillisecondsSinceEpoch(
                  (s.x * Duration.millisecondsPerDay).round(),
                );
                final isTrend = hasTrend && s.barIndex == 1;
                return LineTooltipItem(
                  '${isTrend ? '${tr('avg')} ' : ''}${fmtKg(double.parse(s.y.toStringAsFixed(1)))} ${tr(unit)}\n',
                  TextStyle(
                    color: isTrend ? C.red : C.text,
                    fontWeight: FontWeight.w700,
                  ),
                  children: [
                    if (!isTrend)
                      TextSpan(
                        text: DateFormat('d MMM yyyy').format(d),
                        style: const TextStyle(
                          color: C.text2,
                          fontWeight: FontWeight.w400,
                          fontSize: 12,
                        ),
                      ),
                  ],
                );
              }).toList(),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final p in raw) FlSpot(_x(p.date), p.value)],
              color: hasTrend ? const Color(0xFF5A5A5A) : C.red,
              barWidth: hasTrend ? 1.5 : 3,
              isCurved: false,
              dotData: FlDotData(
                show: raw.length < 60,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: hasTrend ? 2.5 : 3.5,
                  color: hasTrend ? const Color(0xFF8A8A8A) : C.red,
                  strokeWidth: 0,
                ),
              ),
              belowBarData: BarAreaData(
                show: !hasTrend,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    C.red.withValues(alpha: 0.35),
                    C.red.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
            if (hasTrend)
              LineChartBarData(
                spots: [for (final p in trend!) FlSpot(_x(p.date), p.value)],
                color: C.red,
                barWidth: 3.5,
                isCurved: true,
                curveSmoothness: 0.25,
                preventCurveOverShooting: true,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      C.red.withValues(alpha: 0.25),
                      C.red.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static double _niceInterval(double range) {
    if (range <= 0) return 1;
    final raw = range / 4;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final m in [1, 2, 2.5, 5, 10]) {
      if (raw <= m * mag) return m * mag;
    }
    return 10 * mag;
  }
}

/// Trailing moving average over [windowDays] calendar days.
List<TrendPoint> movingAverage(List<TrendPoint> pts, {int windowDays = 7}) {
  final out = <TrendPoint>[];
  for (var i = 0; i < pts.length; i++) {
    final from = pts[i].date.subtract(Duration(days: windowDays - 1));
    var sum = 0.0;
    var n = 0;
    for (var j = i; j >= 0 && !pts[j].date.isBefore(from); j--) {
      sum += pts[j].value;
      n++;
    }
    out.add(TrendPoint(pts[i].date, sum / n));
  }
  return out;
}
