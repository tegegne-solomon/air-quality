import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/csv_downloader.dart';
import '../../../../core/widgets/charts.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../models/air_quality_models.dart';
import '../viewmodels/compare_viewmodel.dart';

class _MetricSpec {
  final String key;
  final String title;
  final String unit;

  const _MetricSpec(this.key, this.title, this.unit);
}

const _chartMetrics = <_MetricSpec>[
  _MetricSpec('dust', 'Dust particles', 'pcs/0.01 cf'),
  _MetricSpec('gas', 'Gas level (MQ135)', 'raw ADC'),
  _MetricSpec('temp', 'Temperature', '°C'),
  _MetricSpec('hum', 'Humidity', '%'),
];

class CompareView extends ConsumerWidget {
  const CompareView({super.key});

  void _downloadCsv(CompareResponseModel? data, String timeRange) {
    if (data == null) return;
    final buffer = StringBuffer();
    buffer.writeln('Location,LocationName,Timestamp_UTC,Temperature_C,Humidity_Pct,Gas_Raw,Dust_Pcs');
    for (final locSeries in data.locations) {
      for (final pt in locSeries.series) {
        buffer.writeln(
          '${locSeries.locationId},${locSeries.locationName ?? ''},'
          '${pt.t.toUtc().toIso8601String()},${pt.temperatureC ?? ''},${pt.humidityPct ?? ''},'
          '${pt.gasRaw ?? ''},${pt.dustPcs ?? ''}',
        );
      }
    }
    downloadCsvFile('air_quality_compare_$timeRange.csv', buffer.toString());
  }

  static List<ChartPoint> _points(
    List<SeriesPointModel> series,
    double? Function(SeriesPointModel) selector,
  ) {
    final points = <ChartPoint>[];
    for (final pt in series) {
      final value = selector(pt);
      if (value != null) points.add(ChartPoint(pt.t, value));
    }
    return points;
  }

  /// Averages values per local hour (UTC+3) for the time-of-day profile.
  static List<double?> _hourlyAverages(
    List<SeriesPointModel> series,
    double? Function(SeriesPointModel) selector,
  ) {
    final sums = List<double>.filled(24, 0);
    final counts = List<int>.filled(24, 0);
    for (final pt in series) {
      final value = selector(pt);
      if (value == null) continue;
      final hour = pt.t.toUtc().add(const Duration(hours: 3)).hour;
      sums[hour] += value;
      counts[hour]++;
    }
    return [
      for (var h = 0; h < 24; h++) counts[h] > 0 ? sums[h] / counts[h] : null,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(compareViewModelProvider);
    final notifier = ref.read(compareViewModelProvider.notifier);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final width = MediaQuery.of(context).size.width;
    final data = state.compareData;
    final palette = isDark ? AppColors.chartSeriesDark : AppColors.chartSeriesLight;
    final locations = data?.locations ?? const <LocationSeriesModel>[];
    final showTimeOfDay = state.timeRange == '7d' || state.timeRange == '30d';

    return SingleChildScrollView(
      padding: EdgeInsets.all(width < 600 ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(
            context,
            state,
            textColor,
            secondary,
            onDownload: data == null || locations.isEmpty
                ? null
                : () => _downloadCsv(data, state.timeRange),
          ),
          const SizedBox(height: 18),
          _buildControls(context, state, notifier, secondary),
          const SizedBox(height: 18),
          if (state.error != null) ...[
            ErrorBanner(
              message: state.error!,
              onRetry: () => notifier.refresh(),
            ),
            const SizedBox(height: 16),
          ],
          if (state.isLoading && data == null)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (state.locations.isEmpty)
            EmptyState(
              icon: Icons.location_off_outlined,
              title: 'No locations to compare',
              message: 'Add at least one monitoring location to compare air quality across stations.',
              action: FilledButton.icon(
                onPressed: () => context.go('/locations'),
                icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                label: const Text('Manage locations'),
              ),
            )
          else if (state.selectedLocationIds.isEmpty)
            const EmptyState(
              icon: Icons.compare_arrows_rounded,
              title: 'Select locations to compare',
              message: 'Choose one or more stations above to overlay their measurements.',
            )
          else if (data != null && locations.isNotEmpty) ...[
            _buildSummaryCard(context, locations, palette, textColor, secondary),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 16.0;
                final twoColumns = constraints.maxWidth >= 900;
                final cardWidth = twoColumns
                    ? (constraints.maxWidth - spacing) / 2
                    : constraints.maxWidth;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final metric in _chartMetrics)
                      SizedBox(
                        width: cardWidth,
                        child: _ChartCard(
                          title: metric.title,
                          unit: metric.unit,
                          legend: _legendEntries(locations, palette),
                          chart: TimeSeriesChart(
                            series: [
                              for (final entry in locations.asMap().entries)
                                ChartSeries(
                                  label: entry.value.locationName ?? entry.value.locationId,
                                  color: palette[entry.key % palette.length],
                                  points: _points(
                                    entry.value.series,
                                    (pt) => _selectOrNull(pt, metric.key),
                                  ),
                                ),
                            ],
                            unit: metric.unit,
                            height: 220,
                            emptyLabel: 'No ${metric.title.toLowerCase()} readings in this range.',
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (showTimeOfDay) ...[
              const SizedBox(height: 16),
              _ChartCard(
                title: 'Average dust by hour of day (UTC+3)',
                unit: 'pcs/0.01 cf',
                subtitle: 'Rush-hour patterns become visible when several days are averaged.',
                legend: _legendEntries(locations, palette),
                chart: HourlyProfileChart(
                  series: [
                    for (final entry in locations.asMap().entries)
                      HourlyProfileSeries(
                        label: entry.value.locationName ?? entry.value.locationId,
                        color: palette[entry.key % palette.length],
                        hourly: _hourlyAverages(entry.value.series, (pt) => pt.dustPcs),
                      ),
                  ],
                  unit: 'pcs',
                  height: 230,
                ),
              ),
            ],
          ] else if (!state.isLoading && state.error == null)
            const EmptyState(
              icon: Icons.timeline_outlined,
              title: 'No comparison data',
              message: 'There are no readings for the selected locations and time range yet.',
            ),
        ],
      ),
    );
  }

  double? _selectOrNull(SeriesPointModel pt, String key) {
    switch (key) {
      case 'dust':
        return pt.dustPcs;
      case 'gas':
        return pt.gasRaw?.toDouble();
      case 'temp':
        return pt.temperatureC;
      case 'hum':
        return pt.humidityPct;
    }
    return null;
  }

  List<({String label, Color color})> _legendEntries(
    List<LocationSeriesModel> locations,
    List<Color> palette,
  ) {
    return [
      for (final entry in locations.asMap().entries)
        (
          label: entry.value.locationName ?? entry.value.locationId,
          color: palette[entry.key % palette.length],
        ),
    ];
  }

  Widget _buildHeader(
    BuildContext context,
    CompareState state,
    Color textColor,
    Color secondary, {
    required VoidCallback? onDownload,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Compare locations',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Overlay dust, gas, temperature and humidity across up to four stations.',
                style: TextStyle(fontSize: 13, color: secondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          onPressed: onDownload,
          icon: const Icon(Icons.download_rounded, size: 17),
          label: const Text('Download CSV'),
        ),
      ],
    );
  }

  Widget _buildControls(
    BuildContext context,
    CompareState state,
    CompareViewModel notifier,
    Color secondary,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.place_outlined, size: 16, color: secondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Locations (max 4 selected)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: secondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final loc in state.locations)
                  FilterChip(
                    label: Text(loc.name),
                    selected: state.selectedLocationIds.contains(loc.id),
                    onSelected: (_) => notifier.toggleLocation(loc.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final entry in const [
                  ('24h', '24 hours'),
                  ('7d', '7 days'),
                  ('30d', '30 days'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2),
                    selected: state.timeRange == entry.$1,
                    onSelected: (selected) {
                      if (selected) notifier.setTimeRange(entry.$1);
                    },
                  ),
                OutlinedButton.icon(
                  onPressed: state.isLoading ? null : () => notifier.refresh(),
                  icon: state.isLoading && state.compareData != null
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Refresh'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    List<LocationSeriesModel> locations,
    List<Color> palette,
    Color textColor,
    Color secondary,
  ) {
    final rows = <DataRow>[];
    for (final entry in locations.asMap().entries) {
      final loc = entry.value;
      final color = palette[entry.key % palette.length];
      final s = loc.summary;
      final metrics = <({String label, MetricSummaryModel? m, String digits})>[
        (label: 'Dust (pcs/0.01 cf)', m: s.dustPcs, digits: '0'),
        (label: 'Gas (raw ADC)', m: s.gasRaw, digits: '0'),
        (label: 'Temperature (°C)', m: s.temperatureC, digits: '1'),
        (label: 'Humidity (%)', m: s.humidityPct, digits: '1'),
      ];
      for (var i = 0; i < metrics.length; i++) {
        final metric = metrics[i];
        String fmt(double? v) => v == null ? '—' : v.toStringAsFixed(metric.digits == '0' ? 0 : 1);
        rows.add(
          DataRow(
            cells: [
              DataCell(
                i == 0
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            loc.locationName ?? loc.locationId,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              DataCell(Text(metric.label)),
              DataCell(Text(fmt(metric.m?.min))),
              DataCell(Text(fmt(metric.m?.avg))),
              DataCell(Text(fmt(metric.m?.max))),
              DataCell(Text(i == 0 ? '${s.poorSharePct.toStringAsFixed(1)}%' : '—')),
              DataCell(Text(i == 0 ? '${s.sampleCount}' : '')),
            ],
          ),
        );
      }
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Summary statistics',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: textColor),
            ),
            const SizedBox(height: 2),
            Text(
              'Poor share = readings where gas > ${AirQualityThresholds.gasPoor} ADC or dust > ${AirQualityThresholds.dustPoor.toStringAsFixed(0)} pcs.',
              style: TextStyle(fontSize: 12, color: secondary),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 24,
                columns: const [
                  DataColumn(label: Text('Location')),
                  DataColumn(label: Text('Metric')),
                  DataColumn(label: Text('Min'), numeric: true),
                  DataColumn(label: Text('Avg'), numeric: true),
                  DataColumn(label: Text('Max'), numeric: true),
                  DataColumn(label: Text('Poor share'), numeric: true),
                  DataColumn(label: Text('Samples'), numeric: true),
                ],
                rows: rows,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final String unit;
  final String? subtitle;
  final List<({String label, Color color})> legend;
  final Widget chart;

  const _ChartCard({
    required this.title,
    required this.unit,
    this.subtitle,
    required this.legend,
    required this.chart,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: textColor),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: TextStyle(fontSize: 12, color: secondary)),
                      ],
                    ],
                  ),
                ),
                Text(unit, style: TextStyle(fontSize: 11.5, color: secondary)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final item in legend)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: item.color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        item.label,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textColor),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            chart,
          ],
        ),
      ),
    );
  }
}
