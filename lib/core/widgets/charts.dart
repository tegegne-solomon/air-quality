import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/air_quality_models.dart';

class ChartPoint {
  final DateTime time;
  final double value;

  const ChartPoint(this.time, this.value);
}

class ChartSeries {
  final String label;
  final Color color;
  final List<ChartPoint> points;

  const ChartSeries({
    required this.label,
    required this.color,
    required this.points,
  });
}

String _formatAxisTime(DateTime time, double spanMinutes) {
  if (spanMinutes <= 24 * 60) return formatAddisAbabaTime(time, pattern: 'HH:mm');
  if (spanMinutes <= 8 * 24 * 60) return formatAddisAbabaTime(time, pattern: 'MM/dd HH:mm');
  return formatAddisAbabaTime(time, pattern: 'MM/dd');
}

String _formatValue(double value) {
  if (value.abs() >= 1000) return value.toStringAsFixed(0);
  if (value.abs() >= 100) return value.toStringAsFixed(0);
  if (value.abs() >= 10) return value.toStringAsFixed(1);
  return value.toStringAsFixed(2);
}

/// Responsive multi-series time chart with a real time axis (not point index).
class TimeSeriesChart extends StatelessWidget {
  final List<ChartSeries> series;
  final String unit;
  final double height;
  final bool showArea;
  final String emptyLabel;

  const TimeSeriesChart({
    super.key,
    required this.series,
    required this.unit,
    this.height = 240,
    this.showArea = true,
    this.emptyLabel = 'No data for this range.',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? const Color(0xFF243247) : const Color(0xFFE2E8F0);
    final secondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final allPoints = series.expand((s) => s.points).toList();
    if (allPoints.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(emptyLabel, style: TextStyle(color: secondary, fontSize: 13)),
        ),
      );
    }

    final times = allPoints.map((p) => p.time).toList();
    final minTime = times.reduce((a, b) => a.isBefore(b) ? a : b);
    final maxTime = times.reduce((a, b) => a.isAfter(b) ? a : b);
    final rawSpanMinutes = maxTime.difference(minTime).inSeconds / 60.0;
    final spanMinutes = rawSpanMinutes <= 0 ? 1.0 : rawSpanMinutes;
    double xOf(DateTime time) => time.difference(minTime).inSeconds / 60.0;

    final values = allPoints.map((p) => p.value).toList();
    var minY = values.reduce(math.min);
    var maxY = values.reduce(math.max);
    if (minY == maxY) {
      final pad = math.max(1.0, minY.abs() * 0.05);
      minY -= pad;
      maxY += pad;
    } else {
      final pad = (maxY - minY) * 0.12;
      minY -= pad;
      maxY += pad;
    }
    final yInterval = (maxY - minY) / 4;
    final xInterval = spanMinutes / 4;
    final singleValue = values.length == 1;

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: spanMinutes,
          minY: minY,
          maxY: maxY,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: yInterval,
            getDrawingHorizontalLine: (value) => FlLine(
              color: border.withValues(alpha: 0.7),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 46,
                interval: yInterval,
                getTitlesWidget: (value, meta) {
                  if (value == minY || value == maxY) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      _formatValue(value),
                      style: TextStyle(fontSize: 10, color: secondary),
                      textAlign: TextAlign.right,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: xInterval,
                getTitlesWidget: (value, meta) {
                  if (value < -0.01 || value > spanMinutes + 0.01) {
                    return const SizedBox.shrink();
                  }
                  final time = minTime.add(Duration(seconds: (value * 60).round()));
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _formatAxisTime(time, spanMinutes),
                      style: TextStyle(fontSize: 10, color: secondary),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            enabled: true,
            touchSpotThreshold: 24,
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (spot) => isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A),
              tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              tooltipRoundedRadius: 8,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (touchedSpots) {
                return touchedSpots.map((spot) {
                  final seriesIndex = spot.barIndex;
                  final label = seriesIndex < series.length ? series[seriesIndex].label : '';
                  final time = minTime.add(Duration(seconds: (spot.x * 60).round()));
                  final textColor = isDark ? const Color(0xFF0F172A) : Colors.white;
                  final valueText = '${_formatValue(spot.y)} $unit';
                  final text = [
                    if (series.length > 1 && label.isNotEmpty) label,
                    '$valueText · ${formatAddisAbabaTime(time, pattern: 'HH:mm')}',
                  ].join('\n');
                  return LineTooltipItem(
                    text,
                    TextStyle(
                      color: textColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  );
                }).toList();
              },
            ),
          ),
          lineBarsData: series.map((s) {
            final spots = s.points
                .map((p) => FlSpot(xOf(p.time), p.value))
                .toList(growable: false);
            return LineChartBarData(
              spots: spots,
              isCurved: spots.length > 2,
              curveSmoothness: 0.22,
              preventCurveOverShooting: true,
              color: s.color,
              barWidth: 2.4,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: singleValue || spots.length <= 10,
                getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                  radius: 3,
                  color: s.color,
                  strokeWidth: 1.5,
                  strokeColor: Theme.of(context).cardTheme.color ?? Colors.white,
                ),
              ),
              belowBarData: BarAreaData(
                show: showArea && series.length == 1,
                color: s.color.withValues(alpha: 0.12),
              ),
            );
          }).toList(),
        ),
        duration: const Duration(milliseconds: 200),
      ),
    );
  }
}

/// Small inline sparkline used on overview metric cards.
class SparklineChart extends StatelessWidget {
  final List<double> values;
  final Color color;

  const SparklineChart({super.key, required this.values, required this.color});

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) {
      return CustomPaint(
        size: const Size(double.infinity, 32),
        painter: _FlatSparkPainter(color.withValues(alpha: 0.25)),
      );
    }
    final spotValues = values.length == 1 ? [values.first, values.first] : values;
    var minValue = spotValues.reduce(math.min);
    var maxValue = spotValues.reduce(math.max);
    if (minValue == maxValue) {
      minValue -= 1;
      maxValue += 1;
    } else {
      final pad = (maxValue - minValue) * 0.18;
      minValue -= pad;
      maxValue += pad;
    }
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (spotValues.length - 1).toDouble(),
        minY: minValue,
        maxY: maxValue,
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(enabled: false),
        lineBarsData: [
          LineChartBarData(
            spots: spotValues
                .asMap()
                .entries
                .map((e) => FlSpot(e.key.toDouble(), e.value))
                .toList(growable: false),
            isCurved: true,
            curveSmoothness: 0.25,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 2,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: color.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlatSparkPainter extends CustomPainter {
  final Color color;

  _FlatSparkPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final y = size.height / 2;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
  }

  @override
  bool shouldRepaint(covariant _FlatSparkPainter oldDelegate) => oldDelegate.color != color;
}

class HourlyProfileSeries {
  final String label;
  final Color color;

  /// Average value for each local hour of day (index 0-23); null when no samples.
  final List<double?> hourly;

  const HourlyProfileSeries({
    required this.label,
    required this.color,
    required this.hourly,
  });
}

/// Average value per hour of day (Africa/Addis_Ababa local time) for one or more series.
class HourlyProfileChart extends StatelessWidget {
  final List<HourlyProfileSeries> series;
  final String unit;
  final double height;
  final String emptyLabel;

  const HourlyProfileChart({
    super.key,
    required this.series,
    required this.unit,
    this.height = 240,
    this.emptyLabel = 'No hourly data for this range.',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? const Color(0xFF243247) : const Color(0xFFE2E8F0);
    final secondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final values = <double>[
      for (final s in series)
        for (final value in s.hourly) ?value,
    ];
    if (values.isEmpty) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(emptyLabel, style: TextStyle(color: secondary, fontSize: 13)),
        ),
      );
    }

    var minY = values.reduce(math.min);
    var maxY = values.reduce(math.max);
    if (minY == maxY) {
      final pad = math.max(1.0, minY.abs() * 0.05);
      minY -= pad;
      maxY += pad;
    } else {
      final pad = (maxY - minY) * 0.12;
      minY -= pad;
      maxY += pad;
    }
    final yInterval = (maxY - minY) / 4;

    return SizedBox(
      height: height,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: 23,
          minY: minY,
          maxY: maxY,
          clipData: const FlClipData.all(),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: yInterval,
            getDrawingHorizontalLine: (value) => FlLine(
              color: border.withValues(alpha: 0.7),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 46,
                interval: yInterval,
                getTitlesWidget: (value, meta) {
                  if (value == minY || value == maxY) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      _formatValue(value),
                      style: TextStyle(fontSize: 10, color: secondary),
                      textAlign: TextAlign.right,
                    ),
                  );
                },
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: 3,
                getTitlesWidget: (value, meta) {
                  final hour = value.round();
                  if ((value - hour).abs() > 0.01 || hour < 0 || hour > 23 || hour % 3 != 0) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${hour.toString().padLeft(2, '0')}:00',
                      style: TextStyle(fontSize: 10, color: secondary),
                    ),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            enabled: true,
            touchSpotThreshold: 24,
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (spot) => isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A),
              tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              tooltipRoundedRadius: 8,
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipItems: (touchedSpots) {
                return touchedSpots.map((spot) {
                  final seriesIndex = spot.barIndex;
                  final label = seriesIndex < series.length ? series[seriesIndex].label : '';
                  final hour = spot.x.round();
                  final textColor = isDark ? const Color(0xFF0F172A) : Colors.white;
                  final text = [
                    if (series.length > 1 && label.isNotEmpty) label,
                    '${_formatValue(spot.y)} $unit · ${hour.toString().padLeft(2, '0')}:00–${((hour + 1) % 24).toString().padLeft(2, '0')}:00',
                  ].join('\n');
                  return LineTooltipItem(
                    text,
                    TextStyle(
                      color: textColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  );
                }).toList();
              },
            ),
          ),
          lineBarsData: series.map((s) {
            final spots = <FlSpot>[
              for (var hour = 0; hour < s.hourly.length && hour < 24; hour++)
                if (s.hourly[hour] != null) FlSpot(hour.toDouble(), s.hourly[hour]!),
            ];
            return LineChartBarData(
              spots: spots,
              isCurved: spots.length > 2,
              curveSmoothness: 0.2,
              preventCurveOverShooting: true,
              color: s.color,
              barWidth: 2.4,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: spots.length <= 8,
                getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                  radius: 3,
                  color: s.color,
                  strokeWidth: 1.5,
                  strokeColor: Theme.of(context).cardTheme.color ?? Colors.white,
                ),
              ),
            );
          }).toList(),
        ),
        duration: const Duration(milliseconds: 200),
      ),
    );
  }
}
