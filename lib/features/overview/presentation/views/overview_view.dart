import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/csv_downloader.dart';
import '../../../../core/providers.dart';
import '../../../../core/widgets/charts.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../models/air_quality_models.dart';
import '../viewmodels/overview_viewmodel.dart';

class OverviewView extends ConsumerStatefulWidget {
  const OverviewView({super.key});

  @override
  ConsumerState<OverviewView> createState() => _OverviewViewState();
}

class _OverviewViewState extends ConsumerState<OverviewView> {
  String _reportTimeRange = '24h';
  bool _isGeneratingReport = false;
  AnalysisModel? _inlineReport;
  String? _reportError;

  Future<void> _generateReport(List<String> locationIds) async {
    if (locationIds.isEmpty) return;
    setState(() {
      _isGeneratingReport = true;
      _reportError = null;
    });
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final now = DateTime.now().toUtc();
      final from = switch (_reportTimeRange) {
        '1h' => now.subtract(const Duration(hours: 1)),
        '24h' => now.subtract(const Duration(hours: 24)),
        '7d' => now.subtract(const Duration(days: 7)),
        _ => now.subtract(const Duration(days: 30)),
      };
      final analysis = await repo.getAnalysis(
        locationIds: locationIds,
        from: from,
        to: now,
      );
      if (!mounted) return;
      setState(() {
        _inlineReport = analysis;
        _isGeneratingReport = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reportError = e.toString().replaceFirst('Exception: ', '');
        _isGeneratingReport = false;
      });
    }
  }

  void _downloadReportTxt(AnalysisModel analysis) {
    final buffer = StringBuffer();
    buffer.writeln('AIR QUALITY COMPARISON REPORT');
    buffer.writeln(
      'Generated at: ${formatAddisAbabaTime(analysis.generatedAt)} (UTC+3)',
    );
    buffer.writeln('--------------------------------------------------\n');
    final report = analysis.report;
    if (report != null) {
      buffer.writeln('OVERVIEW:\n${report.overview}\n');
      buffer.writeln('COMPARISON BY METRIC:');
      for (final metric in report.metrics) {
        buffer.writeln('- ${metric.metric.toUpperCase()}: ${metric.text}');
      }
      buffer.writeln('\nPOSSIBLE EXPLANATIONS:');
      for (final factor in report.explanations) {
        buffer.writeln('- [${factor.locationId.toUpperCase()}] ${factor.text}');
      }
      buffer.writeln('\nLIMITATIONS:\n${report.limitations}\n');
      buffer.writeln('CONCLUSION:\n${report.conclusion}\n');
    } else {
      buffer.writeln(analysis.summary);
    }
    buffer.writeln('--------------------------------------------------');
    buffer.writeln(analysis.disclaimer);
    downloadCsvFile('comparison_report.txt', buffer.toString());
  }

  List<double> _sparkValues(
    List<ReadingModel>? readings,
    double? Function(ReadingModel reading) selector,
  ) {
    if (readings == null || readings.isEmpty) return const [];
    final values = readings.map(selector).whereType<double>().toList();
    return values;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(overviewViewModelProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Theme.of(context).colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final width = MediaQuery.of(context).size.width;

    final onlineCount = state.locations.where((l) => l.online).length;
    var goodCount = 0;
    var moderateCount = 0;
    var poorCount = 0;
    for (final loc in state.locations) {
      final reading = state.readings[loc.id];
      if (reading == null) continue;
      switch (reading.status) {
        case AirQualityStatus.good:
          goodCount++;
          break;
        case AirQualityStatus.moderate:
          moderateCount++;
          break;
        case AirQualityStatus.poor:
          poorCount++;
          break;
      }
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(overviewViewModelProvider.notifier).fetchData(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(width < 600 ? 16 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context, state, textColor, secondary),
            const SizedBox(height: 20),
            if (state.error != null) ...[
              ErrorBanner(
                message: state.error!,
                onRetry: () =>
                    ref.read(overviewViewModelProvider.notifier).fetchData(),
              ),
              const SizedBox(height: 16),
            ],
            _buildSummaryCards(
              context,
              totalLocations: state.locations.length,
              onlineCount: onlineCount,
              goodCount: goodCount,
              moderateCount: moderateCount,
              poorCount: poorCount,
            ),
            const SizedBox(height: 20),
            _buildReportCard(context, state, textColor, secondary),
            const SizedBox(height: 24),
            SectionHeader(
              title: 'Monitoring stations',
              subtitle:
                  'Live readings from each ESP32 sensor node · polled every 30 s',
              trailing: state.isLoading && state.locations.isNotEmpty
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
            ),
            const SizedBox(height: 14),
            if (state.isLoading && state.locations.isEmpty)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (state.locations.isEmpty)
              EmptyState(
                icon: Icons.location_off_outlined,
                title: 'No monitoring locations yet',
                message:
                    'Add a location from the Locations page (or apply backend/seed.sql to the local database).',
                action: FilledButton.icon(
                  onPressed: () => context.go('/locations'),
                  icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                  label: const Text('Manage locations'),
                ),
              )
            else
              Column(
                children: state.locations.map((location) {
                  final reading = state.readings[location.id];
                  final history = state.sparklines[location.id];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _buildLocationCard(
                      context,
                      location,
                      reading,
                      history,
                      isDark,
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    OverviewState state,
    Color textColor,
    Color secondary,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Air quality overview',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.goodDark : AppColors.goodLight,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Updated ${formatAddisAbabaTime(state.lastUpdated, pattern: 'HH:mm:ss')} (UTC+3) · auto-refresh every 30 s',
                      style: TextStyle(fontSize: 12.5, color: secondary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          onPressed: () =>
              ref.read(overviewViewModelProvider.notifier).fetchData(),
          icon: const Icon(Icons.refresh_rounded, size: 17),
          label: const Text('Refresh'),
        ),
      ],
    );
  }

  Widget _buildSummaryCards(
    BuildContext context, {
    required int totalLocations,
    required int onlineCount,
    required int goodCount,
    required int moderateCount,
    required int poorCount,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cards = [
      InfoStatCard(
        label: 'Locations',
        value: '$totalLocations',
        subtitle: '$onlineCount online now',
        icon: Icons.location_on_outlined,
      ),
      InfoStatCard(
        label: 'Good air',
        value: '$goodCount',
        subtitle: 'within normal range',
        icon: Icons.eco_outlined,
        color: isDark ? AppColors.goodDark : AppColors.goodLight,
      ),
      InfoStatCard(
        label: 'Moderate',
        value: '$moderateCount',
        subtitle: 'elevated readings',
        icon: Icons.warning_amber_rounded,
        color: isDark ? AppColors.moderateDark : AppColors.moderateLight,
      ),
      InfoStatCard(
        label: 'Poor',
        value: '$poorCount',
        subtitle: 'above poor threshold',
        icon: Icons.dangerous_outlined,
        color: isDark ? AppColors.poorDark : AppColors.poorLight,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final columns = constraints.maxWidth >= 860
            ? 4
            : constraints.maxWidth >= 480
            ? 2
            : 2;
        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map((card) => SizedBox(width: cardWidth, child: card))
              .toList(),
        );
      },
    );
  }

  Widget _buildReportCard(
    BuildContext context,
    OverviewState state,
    Color textColor,
    Color secondary,
  ) {
    final report = _inlineReport?.report;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.auto_awesome_outlined,
                    size: 17,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI comparison report',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Written interpretation of all monitored locations for the selected period.',
                        style: TextStyle(fontSize: 12.5, color: secondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ...const [
                  ('1h', 'Last hour'),
                  ('24h', '24 hours'),
                  ('7d', '7 days'),
                  ('30d', '30 days'),
                ].map((entry) {
                  return ChoiceChip(
                    label: Text(entry.$2),
                    selected: _reportTimeRange == entry.$1,
                    onSelected: (selected) {
                      if (selected) setState(() => _reportTimeRange = entry.$1);
                    },
                  );
                }),
                FilledButton.icon(
                  onPressed: _isGeneratingReport || state.locations.isEmpty
                      ? null
                      : () => _generateReport(
                          state.locations.map((l) => l.id).toList(),
                        ),
                  icon: _isGeneratingReport
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.insights_outlined, size: 17),
                  label: Text(
                    _isGeneratingReport ? 'Generating…' : 'Generate report',
                  ),
                ),
              ],
            ),
            if (_reportError != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(
                message: _reportError!,
                onRetry: () =>
                    _generateReport(state.locations.map((l) => l.id).toList()),
              ),
            ],
            if (_inlineReport != null && !_isGeneratingReport) ...[
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 14),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Generated ${formatAddisAbabaTime(_inlineReport!.generatedAt)} (UTC+3)',
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      final text = report != null
                          ? report.overview
                          : _inlineReport!.summary;
                      Clipboard.setData(ClipboardData(text: text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Report copied to clipboard.'),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text('Copy'),
                  ),
                  TextButton.icon(
                    onPressed: () => _downloadReportTxt(_inlineReport!),
                    icon: const Icon(Icons.download_rounded, size: 15),
                    label: const Text('Download'),
                  ),
                  TextButton(
                    onPressed: () => context.go('/analysis'),
                    child: const Text('Open in Analysis'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (report != null) ...[
                Text(
                  report.overview,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: textColor,
                  ),
                ),
                if (report.metrics.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: report.metrics
                        .map(
                          (metric) => Container(
                            padding: const EdgeInsets.all(12),
                            constraints: const BoxConstraints(maxWidth: 360),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  metric.metric.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  metric.text,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.4,
                                    color: textColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (report.explanations.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Possible explanations',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  ...report.explanations.map(
                    (factor) => Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '• [${factor.locationId.toUpperCase()}] ${factor.text}',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.45,
                          color: textColor,
                        ),
                      ),
                    ),
                  ),
                ],
                if (report.limitations.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Limitations: ${report.limitations}',
                    style: TextStyle(
                      fontSize: 12,
                      color: secondary,
                      height: 1.45,
                    ),
                  ),
                ],
                if (report.conclusion.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    report.conclusion,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.45,
                      color: textColor,
                    ),
                  ),
                ],
              ] else ...[
                Text(
                  _inlineReport!.summary,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: textColor,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _inlineReport!.disclaimer,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: secondary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLocationCard(
    BuildContext context,
    LocationModel location,
    ReadingModel? reading,
    List<ReadingModel>? history,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final status = reading?.status;
    final statusColor = location.online
        ? AppColors.statusColor(status, isDark: isDark)
        : AppColors.offline;
    final borderColor = theme.dividerTheme.color ?? const Color(0xFFE2E8F0);
    final deviceStatus = reading?.deviceStatus ?? DeviceStatus.normal;
    final hasDeviceIssue = deviceStatus != DeviceStatus.normal;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 4,
              child: Container(color: statusColor),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        location.name,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      StatusPill(
                        label: location.online ? 'Online' : 'Offline',
                        color: location.online
                            ? (isDark
                                  ? AppColors.goodDark
                                  : AppColors.goodLight)
                            : AppColors.offline,
                        dense: true,
                      ),
                      if (reading != null)
                        StatusPill(
                          label: airQualityStatusLabel(reading.status),
                          color: AppColors.statusColor(
                            reading.status,
                            isDark: isDark,
                          ),
                          dense: true,
                        ),
                      if (hasDeviceIssue)
                        StatusPill(
                          label: deviceStatusLabel(deviceStatus),
                          color: AppColors.deviceStatusColor(
                            deviceStatus,
                            isDark: isDark,
                          ),
                          icon: deviceStatus == DeviceStatus.sensorFault
                              ? Icons.build_outlined
                              : Icons.notification_important_outlined,
                          dense: true,
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${location.type}${location.lastSeen != null ? ' · last seen ${formatRelativeTime(location.lastSeen)}' : ''}',
                    style: TextStyle(fontSize: 12.5, color: secondary),
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const spacing = 10.0;
                      final columns = constraints.maxWidth >= 600
                          ? 2
                          : constraints.maxWidth >= 380
                          ? 2
                          : 1;
                      final tileWidth =
                          (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;
                      final tiles = [
                        _metricTile(
                          context,
                          label: 'Temperature',
                          value: reading?.temperatureC != null
                              ? reading!.temperatureC!.toStringAsFixed(1)
                              : null,
                          unit: '°C',
                          icon: Icons.thermostat_rounded,
                          color: AppColors.metricColor('temp', isDark: isDark),
                          values: _sparkValues(history, (r) => r.temperatureC),
                          tileWidth: tileWidth,
                        ),
                        _metricTile(
                          context,
                          label: 'Humidity',
                          value: reading?.humidityPct != null
                              ? reading!.humidityPct!.toStringAsFixed(1)
                              : null,
                          unit: '%',
                          icon: Icons.water_drop_outlined,
                          color: AppColors.metricColor('hum', isDark: isDark),
                          values: _sparkValues(history, (r) => r.humidityPct),
                          tileWidth: tileWidth,
                        ),
                        _metricTile(
                          context,
                          label: 'Gas level (MQ135)',
                          value: reading?.gasRaw?.toString(),
                          unit: 'raw ADC',
                          icon: Icons.air_rounded,
                          color: AppColors.metricColor('gas', isDark: isDark),
                          values: _sparkValues(
                            history,
                            (r) => r.gasRaw?.toDouble(),
                          ),
                          tileWidth: tileWidth,
                        ),
                        _metricTile(
                          context,
                          label: 'Dust particles',
                          value: reading?.dustPcs != null
                              ? reading!.dustPcs!.toStringAsFixed(0)
                              : null,
                          unit: 'pcs/0.01cf',
                          icon: Icons.grain_rounded,
                          color: AppColors.metricColor('dust', isDark: isDark),
                          values: _sparkValues(history, (r) => r.dustPcs),
                          tileWidth: tileWidth,
                        ),
                      ];
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: tiles,
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${location.lat.toStringAsFixed(4)}, ${location.lng.toStringAsFixed(4)}',
                        style: TextStyle(fontSize: 11.5, color: secondary),
                      ),
                      TextButton.icon(
                        onPressed:
                            location.deviceId == null ||
                                location.deviceId!.isEmpty
                            ? null
                            : () => context.go(
                                '/history?location_id=${Uri.encodeComponent(location.id)}',
                              ),
                        icon: const Icon(Icons.show_chart_rounded, size: 16),
                        label: const Text('View history'),
                      ),
                      TextButton.icon(
                        onPressed: () => context.go(
                          '/alerts?location_id=${Uri.encodeComponent(location.id)}',
                        ),
                        icon: const Icon(
                          Icons.notifications_none_rounded,
                          size: 16,
                        ),
                        label: const Text('Alerts'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricTile(
    BuildContext context, {
    required String label,
    required String? value,
    required String unit,
    required IconData icon,
    required Color color,
    required List<double> values,
    required double tileWidth,
  }) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.6);
    final hasValue = value != null;
    return SizedBox(
      width: tileWidth,
      height: 104,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: (theme.dividerTheme.color ?? const Color(0xFFE2E8F0))
                .withValues(alpha: 0.8),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(icon, size: 15, color: color),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 54,
                  height: 26,
                  child: SparklineChart(values: values, color: color),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    hasValue ? value : 'No data yet',
                    style: TextStyle(
                      fontSize: hasValue ? 22 : 13,
                      fontWeight: FontWeight.w700,
                      color: hasValue ? textColor : secondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hasValue) ...[
                  const SizedBox(width: 5),
                  Text(
                    unit,
                    style: TextStyle(fontSize: 10.5, color: secondary),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
