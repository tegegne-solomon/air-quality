import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/csv_downloader.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../models/air_quality_models.dart';
import '../viewmodels/analysis_viewmodel.dart';

class AnalysisView extends ConsumerStatefulWidget {
  const AnalysisView({super.key});

  @override
  ConsumerState<AnalysisView> createState() => _AnalysisViewState();
}

class _AnalysisViewState extends ConsumerState<AnalysisView> {
  String? _appliedQueryIds;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final raw = GoRouterState.of(context).uri.queryParameters['location_ids'];
    if (raw == null || raw.trim().isEmpty || raw == _appliedQueryIds) return;
    _appliedQueryIds = raw;
    final ids = raw
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(4)
        .toList();
    if (ids.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(analysisViewModelProvider.notifier);
      notifier.setSelectedLocations(ids);
      notifier.reloadLocations();
    });
  }

  String _reportAsText(AnalysisModel analysis) {
    final buffer = StringBuffer();
    buffer.writeln('AI DATA ANALYSIS REPORT');
    buffer.writeln('Generated at: ${formatAddisAbabaTime(analysis.generatedAt)} (UTC+3)');
    buffer.writeln('--------------------------------------------------\n');
    final report = analysis.report;
    if (report != null) {
      buffer.writeln('OVERVIEW:\n${report.overview}\n');
      if (report.metrics.isNotEmpty) {
        buffer.writeln('COMPARISON BY METRIC:');
        for (final m in report.metrics) {
          buffer.writeln('- ${_prettyMetric(m.metric)}: ${m.text}');
        }
        buffer.writeln();
      }
      if (report.explanations.isNotEmpty) {
        buffer.writeln('POSSIBLE EXPLANATIONS:');
        for (final f in report.explanations) {
          buffer.writeln('- [${f.locationId.toUpperCase()}] ${f.text}');
        }
        buffer.writeln();
      }
      if (report.limitations.isNotEmpty) {
        buffer.writeln('LIMITATIONS:\n${report.limitations}\n');
      }
      if (report.conclusion.isNotEmpty) {
        buffer.writeln('CONCLUSION:\n${report.conclusion}\n');
      }
    } else {
      buffer.writeln(analysis.summary);
    }
    buffer.writeln('--------------------------------------------------');
    buffer.writeln(analysis.disclaimer);
    return buffer.toString();
  }

  String _prettyMetric(String metric) {
    final cleaned = metric.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return 'Metric';
    return cleaned
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  String _friendlyError(String error) {
    final text = error.replaceFirst('Exception: ', '').trim();
    final lower = text.toLowerCase();
    if (lower.contains('not configured') || lower.contains('ai_key')) {
      return 'AI analysis is not configured on the server. Add an AI_KEY secret to the Worker to enable it.';
    }
    if (text.contains('404') || lower.contains('no readings')) {
      return 'No readings were recorded for the selected locations in that period. Try a wider time range.';
    }
    if (text.contains('429') || lower.contains('too many')) {
      return 'Too many requests right now. Please wait a moment and try again.';
    }
    if (text.contains('502') || text.contains('503') || lower.contains('unreachable') || lower.contains('unreadable')) {
      return 'The AI service is temporarily unavailable. Please retry in a moment.';
    }
    if (text.contains('422')) {
      return 'Check that at least one location and a valid time range are selected.';
    }
    return text.isEmpty ? 'Something went wrong while generating the analysis.' : text;
  }

  String _locationName(String id) {
    final locations = ref.read(analysisViewModelProvider).locations;
    for (final loc in locations) {
      if (loc.id == id) return loc.name;
    }
    return id.isEmpty ? 'Location' : id;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(analysisViewModelProvider);
    final notifier = ref.read(analysisViewModelProvider.notifier);
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final width = MediaQuery.of(context).size.width;
    final analysis = state.analysis;
    final report = analysis?.report;

    return SingleChildScrollView(
      padding: EdgeInsets.all(width < 600 ? 16 : 24),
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
                      'AI analysis',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Generate a plain-language comparison of station statistics and site notes.',
                      style: TextStyle(fontSize: 13, color: secondary),
                    ),
                  ],
                ),
              ),
              if (analysis != null) ...[
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _reportAsText(analysis)));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Report copied to clipboard.')),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    downloadCsvFile('ai_analysis_report.txt', _reportAsText(analysis));
                  },
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Download'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          Card(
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
                          'Locations to analyse (up to 4)',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: secondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (state.locations.isEmpty)
                    Text('No locations configured yet.', style: TextStyle(fontSize: 13, color: secondary))
                  else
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
                  const SizedBox(height: 14),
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
                      FilledButton.icon(
                        onPressed: state.isLoading || state.selectedLocationIds.isEmpty
                            ? null
                            : () => notifier.generateAnalysis(forceRegenerate: true),
                        icon: state.isLoading
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_awesome_outlined, size: 17),
                        label: Text(
                          state.isLoading
                              ? 'Generating…'
                              : (analysis != null ? 'Regenerate analysis' : 'Generate analysis'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (state.error != null) ...[
            ErrorBanner(
              message: _friendlyError(state.error!),
              onRetry: state.selectedLocationIds.isEmpty
                  ? null
                  : () => notifier.generateAnalysis(forceRegenerate: true),
            ),
            const SizedBox(height: 16),
          ],
          if (state.isLoading && analysis == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(48),
                child: Center(
                  child: Column(
                    children: [
                      const CircularProgressIndicator(strokeWidth: 2),
                      const SizedBox(height: 14),
                      Text(
                        'Analysing station statistics… this can take a few seconds.',
                        style: TextStyle(fontSize: 13, color: secondary),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (state.locations.isEmpty)
            EmptyState(
              icon: Icons.location_off_outlined,
              title: 'No locations configured',
              message: 'Add monitoring locations before requesting an AI comparison.',
              action: FilledButton.icon(
                onPressed: () => context.go('/locations'),
                icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                label: const Text('Manage locations'),
              ),
            )
          else if (analysis == null)
            EmptyState(
              icon: Icons.auto_awesome_outlined,
              title: 'Generate an AI comparison',
              message:
                  'Choose one or more stations and a time range above, then generate a summary. '
                  'The report only interprets measured averages and ranges using the notes stored for each site.',
              action: state.isLoading
                  ? null
                  : FilledButton.icon(
                      onPressed: state.selectedLocationIds.isEmpty
                          ? null
                          : () => notifier.generateAnalysis(forceRegenerate: true),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: const Text('Generate analysis'),
                    ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(
                            Icons.insights_outlined,
                            size: 19,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Interpretation report',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textColor),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Generated ${formatAddisAbabaTime(analysis.generatedAt)} (UTC+3)',
                                style: TextStyle(fontSize: 12, color: secondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 28),
                    if (report != null) ...[
                      if (report.overview.isNotEmpty) ...[
                        Text('Overview', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: textColor)),
                        const SizedBox(height: 6),
                        Text(
                          report.overview,
                          style: TextStyle(fontSize: 14, height: 1.55, color: textColor),
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (report.metrics.isNotEmpty) ...[
                        Text('Comparison by metric', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: textColor)),
                        const SizedBox(height: 10),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            const spacing = 10.0;
                            final columns = constraints.maxWidth >= 760
                                ? 2
                                : constraints.maxWidth >= 460
                                    ? 2
                                    : 1;
                            final tileWidth = (constraints.maxWidth - spacing * (columns - 1)) / columns;
                            return Wrap(
                              spacing: spacing,
                              runSpacing: spacing,
                              children: [
                                for (final metric in report.metrics)
                                  SizedBox(
                                    width: tileWidth,
                                    child: Container(
                                      padding: const EdgeInsets.all(13),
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
                                        children: [
                                          Text(
                                            _prettyMetric(metric.metric).toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.6,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            metric.text,
                                            style: TextStyle(fontSize: 12.5, height: 1.45, color: textColor),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (report.explanations.isNotEmpty) ...[
                        Text('Possible explanations', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: textColor)),
                        const SizedBox(height: 8),
                        for (final factor in report.explanations)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      style: TextStyle(fontSize: 13, height: 1.5, color: textColor),
                                      children: [
                                        TextSpan(
                                          text: '${_locationName(factor.locationId)}: ',
                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                        ),
                                        TextSpan(text: factor.text),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 10),
                      ],
                      if (report.limitations.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded, size: 16, color: secondary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Limitations: ${report.limitations}',
                                  style: TextStyle(fontSize: 12.5, height: 1.45, color: secondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (report.conclusion.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: theme.colorScheme.primary.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Conclusion',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                report.conclusion,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.45, color: textColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                    ] else ...[
                      Text(
                        analysis.summary,
                        style: TextStyle(fontSize: 14, height: 1.55, color: textColor),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _buildDataUsed(analysis, secondary),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: theme.dividerTheme.color ?? const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Text(
                        analysis.disclaimer,
                        style: TextStyle(fontSize: 11.5, color: secondary, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDataUsed(AnalysisModel analysis, Color secondary) {
    final dataUsed = analysis.dataUsed;
    final rawCounts = dataUsed['sample_count'];
    final counts = <String>[];
    if (rawCounts is Map) {
      for (final entry in rawCounts.entries) {
        counts.add('${_locationName(entry.key.toString())}: ${entry.value}');
      }
    }
    final from = parseApiDateTime(dataUsed['from']);
    final to = parseApiDateTime(dataUsed['to']);
    final rangeText = from != null && to != null
        ? '${formatAddisAbabaTime(from, pattern: 'yyyy-MM-dd HH:mm')} → ${formatAddisAbabaTime(to, pattern: 'yyyy-MM-dd HH:mm')} (UTC+3)'
        : 'selected period';
    return Wrap(
      spacing: 18,
      runSpacing: 6,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_bottom_rounded, size: 14, color: secondary),
            const SizedBox(width: 5),
            Text('Data range: $rangeText', style: TextStyle(fontSize: 12, color: secondary)),
          ],
        ),
        if (counts.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.dataset_outlined, size: 14, color: secondary),
              const SizedBox(width: 5),
              Text('Samples used: ${counts.join(' · ')}', style: TextStyle(fontSize: 12, color: secondary)),
            ],
          ),
      ],
    );
  }
}
