import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/csv_downloader.dart';
import '../../../../core/widgets/charts.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../models/air_quality_models.dart';
import '../viewmodels/history_viewmodel.dart';

class HistoryView extends ConsumerStatefulWidget {
  const HistoryView({super.key});

  @override
  ConsumerState<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends ConsumerState<HistoryView> {
  int _rowsPerPage = 10;
  int _currentPage = 0;
  String? _appliedQueryLocation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final requested = GoRouterState.of(
      context,
    ).uri.queryParameters['location_id'];
    if (requested != null &&
        requested.isNotEmpty &&
        requested != _appliedQueryLocation) {
      _appliedQueryLocation = requested;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _currentPage = 0);
        ref.read(historyViewModelProvider.notifier).setLocation(requested);
      });
    }
  }

  void _downloadCsv(
    List<ReadingModel> readings,
    String locationId,
    String timeRange,
  ) {
    if (readings.isEmpty) return;
    final buffer = StringBuffer();
    buffer.writeln(
      'LocationId,Timestamp_TimestampUTC,Temperature_C,Humidity_Pct,Gas_Raw,Dust_Pcs,Status',
    );
    for (final reading in readings) {
      buffer.writeln(
        '${reading.locationId},${reading.timestamp.toUtc().toIso8601String()},'
        '${reading.temperatureC ?? ''},${reading.humidityPct ?? ''},'
        '${reading.gasRaw ?? ''},${reading.dustPcs ?? ''},${airQualityStatusToString(reading.status)}',
      );
    }
    downloadCsvFile(
      'air_quality_${locationId}_$timeRange.csv',
      buffer.toString(),
    );
  }

  double? _average(Iterable<double?> values) {
    final list = values.whereType<double>().toList();
    if (list.isEmpty) return null;
    return list.reduce((a, b) => a + b) / list.length;
  }

  String _fmt(double? value, int digits) =>
      value == null ? '—' : value.toStringAsFixed(digits);

  List<ChartPoint> _points(
    List<ReadingModel> readings,
    double? Function(ReadingModel reading) selector,
  ) {
    return readings
        .map((r) {
          final value = selector(r);
          return value == null ? null : ChartPoint(r.timestamp, value);
        })
        .whereType<ChartPoint>()
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(historyViewModelProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final readings = state.readings;

    final avgTemp = _average(readings.map((r) => r.temperatureC));
    final avgHum = _average(readings.map((r) => r.humidityPct));
    final avgGas = _average(readings.map((r) => r.gasRaw?.toDouble()));
    final avgDust = _average(readings.map((r) => r.dustPcs));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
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
                      'History & analytics',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Inspect sensor readings over time and export them as CSV. '
                      'Longer ranges are resampled (15 min / 2 h buckets) to cover the full period.',
                      style: TextStyle(fontSize: 13, color: secondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: readings.isEmpty
                    ? null
                    : () => _downloadCsv(
                        readings,
                        state.locationId,
                        state.timeRange,
                      ),
                icon: const Icon(Icons.download_rounded, size: 17),
                label: const Text('Download CSV'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('history-location-${state.locationId}'),
                      initialValue:
                          state.locations.any((l) => l.id == state.locationId)
                          ? state.locationId
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Location',
                        prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                      ),
                      items: state.locations
                          .map(
                            (location) => DropdownMenuItem(
                              value: location.id,
                              child: Text(
                                location.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => _currentPage = 0);
                        ref
                            .read(historyViewModelProvider.notifier)
                            .setLocation(value);
                      },
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in const [
                        ('1h', 'Last hour'),
                        ('24h', '24 hours'),
                        ('7d', '7 days'),
                      ])
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: state.timeRange == entry.$1,
                          onSelected: (selected) {
                            if (!selected) return;
                            setState(() => _currentPage = 0);
                            ref
                                .read(historyViewModelProvider.notifier)
                                .setTimeRange(entry.$1);
                          },
                        ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        ref.read(historyViewModelProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (state.isLoading && readings.isEmpty)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (state.error != null && readings.isEmpty)
            ErrorBanner(
              message: state.error!,
              onRetry: () =>
                  ref.read(historyViewModelProvider.notifier).refresh(),
            )
          else if (state.locations.isEmpty)
            const EmptyState(
              icon: Icons.location_off_outlined,
              title: 'No locations configured',
              message: 'Add a location before exploring historical readings.',
            )
          else if (readings.isEmpty)
            EmptyState(
              icon: Icons.timeline_outlined,
              title: 'No readings in this range',
              message:
                  'Try a wider time range, or check that the sensor node is online.',
              action: OutlinedButton(
                onPressed: () =>
                    ref.read(historyViewModelProvider.notifier).refresh(),
                child: const Text('Refresh'),
              ),
            )
          else ...[
            if (state.error != null) ...[
              ErrorBanner(
                message: state.error!,
                onRetry: () =>
                    ref.read(historyViewModelProvider.notifier).refresh(),
              ),
              const SizedBox(height: 16),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 12.0;
                final columns = constraints.maxWidth >= 760 ? 4 : 2;
                final cardWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    SizedBox(
                      width: cardWidth,
                      child: InfoStatCard(
                        label: 'Avg temperature',
                        value: '${_fmt(avgTemp, 1)} °C',
                        subtitle: '${readings.length} samples',
                        icon: Icons.thermostat_rounded,
                        color: AppColors.metricColor('temp', isDark: isDark),
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: InfoStatCard(
                        label: 'Avg humidity',
                        value: '${_fmt(avgHum, 1)} %',
                        icon: Icons.water_drop_outlined,
                        color: AppColors.metricColor('hum', isDark: isDark),
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: InfoStatCard(
                        label: 'Avg gas',
                        value: '${_fmt(avgGas, 0)} ADC',
                        icon: Icons.air_rounded,
                        color: AppColors.metricColor('gas', isDark: isDark),
                      ),
                    ),
                    SizedBox(
                      width: cardWidth,
                      child: InfoStatCard(
                        label: 'Avg dust',
                        value: '${_fmt(avgDust, 0)} pcs',
                        icon: Icons.grain_rounded,
                        color: AppColors.metricColor('dust', isDark: isDark),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 16.0;
                final wide = constraints.maxWidth >= 900;
                final chartWidth = wide
                    ? (constraints.maxWidth - spacing) / 2
                    : constraints.maxWidth;
                final charts = [
                  _chartCard(
                    context,
                    title: 'Dust particles',
                    unit: 'pcs/0.01 cf',
                    color: AppColors.metricColor('dust', isDark: isDark),
                    points: _points(readings, (r) => r.dustPcs),
                    width: chartWidth,
                  ),
                  _chartCard(
                    context,
                    title: 'Gas level (MQ135)',
                    unit: 'raw ADC',
                    color: AppColors.metricColor('gas', isDark: isDark),
                    points: _points(readings, (r) => r.gasRaw?.toDouble()),
                    width: chartWidth,
                  ),
                  _chartCard(
                    context,
                    title: 'Temperature',
                    unit: '°C',
                    color: AppColors.metricColor('temp', isDark: isDark),
                    points: _points(readings, (r) => r.temperatureC),
                    width: chartWidth,
                  ),
                  _chartCard(
                    context,
                    title: 'Humidity',
                    unit: '%',
                    color: AppColors.metricColor('hum', isDark: isDark),
                    points: _points(readings, (r) => r.humidityPct),
                    width: chartWidth,
                  ),
                ];
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: charts,
                );
              },
            ),
            const SizedBox(height: 18),
            _buildTableCard(context, state, readings),
          ],
        ],
      ),
    );
  }

  Widget _chartCard(
    BuildContext context, {
    required String title,
    required String unit,
    required Color color,
    required List<ChartPoint> points,
    required double width,
  }) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  Text(
                    unit,
                    style: TextStyle(fontSize: 11.5, color: secondary),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TimeSeriesChart(
                series: [
                  ChartSeries(label: title, color: color, points: points),
                ],
                unit: unit,
                height: 210,
                emptyLabel: 'No $title readings in this range.',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTableCard(
    BuildContext context,
    HistoryState state,
    List<ReadingModel> readings,
  ) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final totalPages = math.max(1, (readings.length / _rowsPerPage).ceil());
    final pageIndex = _currentPage.clamp(0, totalPages - 1);
    final startIndex = pageIndex * _rowsPerPage;
    final endIndex = math.min(startIndex + _rowsPerPage, readings.length);
    final pageReadings = readings.sublist(startIndex, endIndex);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Readings table',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${readings.length} ${state.timeRange == '24h' || state.timeRange == '7d' ? 'time buckets' : 'readings'} · newest last',
                        style: TextStyle(fontSize: 12, color: secondary),
                      ),
                    ],
                  ),
                ),
                DropdownButton<int>(
                  value: _rowsPerPage,
                  items: const [10, 25, 50]
                      .map(
                        (value) => DropdownMenuItem(
                          value: value,
                          child: Text('$value rows'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _rowsPerPage = value;
                      _currentPage = 0;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 24,
                columns: const [
                  DataColumn(label: Text('Timestamp (UTC+3)')),
                  DataColumn(label: Text('Temp (°C)'), numeric: true),
                  DataColumn(label: Text('Humidity (%)'), numeric: true),
                  DataColumn(label: Text('Gas (ADC)'), numeric: true),
                  DataColumn(label: Text('Dust (pcs)'), numeric: true),
                  DataColumn(label: Text('Status')),
                ],
                rows: pageReadings
                    .map(
                      (reading) => DataRow(
                        cells: [
                          DataCell(
                            Text(formatAddisAbabaTime(reading.timestamp)),
                          ),
                          DataCell(
                            Text(
                              reading.temperatureC?.toStringAsFixed(1) ?? '—',
                            ),
                          ),
                          DataCell(
                            Text(
                              reading.humidityPct?.toStringAsFixed(1) ?? '—',
                            ),
                          ),
                          DataCell(Text(reading.gasRaw?.toString() ?? '—')),
                          DataCell(
                            Text(reading.dustPcs?.toStringAsFixed(0) ?? '—'),
                          ),
                          DataCell(
                            StatusPill(
                              label: airQualityStatusLabel(reading.status),
                              color: AppColors.statusColor(
                                reading.status,
                                isDark:
                                    Theme.of(context).brightness ==
                                    Brightness.dark,
                              ),
                              dense: true,
                            ),
                          ),
                        ],
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  'Page ${pageIndex + 1} of $totalPages',
                  style: TextStyle(fontSize: 12.5, color: secondary),
                ),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: 'Previous page',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: pageIndex > 0
                      ? () => setState(() => _currentPage = pageIndex - 1)
                      : null,
                ),
                IconButton(
                  tooltip: 'Next page',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: pageIndex < totalPages - 1
                      ? () => setState(() => _currentPage = pageIndex + 1)
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
