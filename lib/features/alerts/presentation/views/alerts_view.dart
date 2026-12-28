import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../models/air_quality_models.dart';
import '../viewmodels/alerts_viewmodel.dart';

class AlertsView extends ConsumerStatefulWidget {
  const AlertsView({super.key});

  @override
  ConsumerState<AlertsView> createState() => _AlertsViewState();
}

class _AlertsViewState extends ConsumerState<AlertsView> {
  String? _appliedQueryLocation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final requested = GoRouterState.of(context).uri.queryParameters['location_id'];
    if (requested != null && requested.isNotEmpty && requested != _appliedQueryLocation) {
      _appliedQueryLocation = requested;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(alertsViewModelProvider.notifier).setLocation(requested);
      });
    }
  }

  Color _kindColor(AlertKind kind, bool isDark) {
    switch (kind) {
      case AlertKind.alert:
        return isDark ? AppColors.poorDark : AppColors.poorLight;
      case AlertKind.normal:
        return isDark ? AppColors.goodDark : AppColors.goodLight;
      case AlertKind.fault:
        return isDark ? AppColors.moderateDark : AppColors.moderateLight;
    }
  }

  IconData _kindIcon(AlertKind kind) {
    switch (kind) {
      case AlertKind.alert:
        return Icons.warning_amber_rounded;
      case AlertKind.normal:
        return Icons.check_circle_outline_rounded;
      case AlertKind.fault:
        return Icons.build_circle_outlined;
    }
  }

  String _kindLabel(AlertKind kind) {
    switch (kind) {
      case AlertKind.alert:
        return 'Alert';
      case AlertKind.normal:
        return 'Back to normal';
      case AlertKind.fault:
        return 'Sensor fault';
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(alertsViewModelProvider);
    final notifier = ref.read(alertsViewModelProvider.notifier);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final width = MediaQuery.of(context).size.width;

    final alertCount = state.alerts.where((a) => a.kind == AlertKind.alert).length;
    final normalCount = state.alerts.where((a) => a.kind == AlertKind.normal).length;
    final faultCount = state.alerts.where((a) => a.kind == AlertKind.fault).length;
    final selectedId = state.locations.any((l) => l.id == state.locationId)
        ? state.locationId
        : null;

    return Padding(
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
                      'Alerts & sensor events',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'Threshold alarms, recoveries and sensor faults recorded by the nodes.',
                      style: TextStyle(fontSize: 13, color: secondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: state.isLoading ? null : () => notifier.refresh(),
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Refresh'),
              ),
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
                      Expanded(
                        child: state.locations.isEmpty
                            ? Text(
                                'No monitoring locations configured',
                                style: TextStyle(fontSize: 13, color: secondary),
                              )
                            : DropdownButtonFormField<String>(
                                key: ValueKey('alert-location-$selectedId'),
                                initialValue: selectedId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Location',
                                  prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                                ),
                                items: state.locations
                                    .map(
                                      (loc) => DropdownMenuItem(
                                        value: loc.id,
                                        child: Text(loc.name, overflow: TextOverflow.ellipsis),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (value) {
                                  if (value != null) notifier.setLocation(value);
                                },
                              ),
                      ),
                    ],
                  ),
                  if (state.locations.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusPill(
                          label: '$alertCount alert${alertCount == 1 ? '' : 's'}',
                          color: _kindColor(AlertKind.alert, isDark),
                          icon: _kindIcon(AlertKind.alert),
                          dense: true,
                        ),
                        StatusPill(
                          label: '$normalCount recovered',
                          color: _kindColor(AlertKind.normal, isDark),
                          icon: _kindIcon(AlertKind.normal),
                          dense: true,
                        ),
                        StatusPill(
                          label: '$faultCount fault${faultCount == 1 ? '' : 's'}',
                          color: _kindColor(AlertKind.fault, isDark),
                          icon: _kindIcon(AlertKind.fault),
                          dense: true,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (state.error != null) ...[
            ErrorBanner(message: state.error!, onRetry: () => notifier.refresh()),
            const SizedBox(height: 16),
          ],
          Expanded(
            child: state.isLoading && state.alerts.isEmpty
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : state.locations.isEmpty
                    ? EmptyState(
                        icon: Icons.location_off_outlined,
                        title: 'No locations configured',
                        message: 'Add a monitoring location before alerts can be recorded.',
                        action: FilledButton.icon(
                          onPressed: () => context.go('/locations'),
                          icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                          label: const Text('Manage locations'),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => notifier.refresh(),
                        child: state.alerts.isEmpty
                            ? ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                children: [
                                  SizedBox(
                                    height: 320,
                                    child: EmptyState(
                                      icon: Icons.notifications_none_rounded,
                                      title: 'No alerts yet',
                                      message: state.isLoading
                                          ? 'Loading alerts…'
                                          : 'This station has no recorded threshold alarms, recoveries or sensor faults.',
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                itemCount: state.alerts.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final alert = state.alerts[index];
                                  final color = _kindColor(alert.kind, isDark);
                                  return Container(
                                    decoration: BoxDecoration(
                                      color: theme.cardTheme.color,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: theme.dividerTheme.color ?? const Color(0xFFE2E8F0),
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(11),
                                      child: IntrinsicHeight(
                                        child: Row(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            Container(width: 4, color: color),
                                            Expanded(
                                              child: Padding(
                                                padding: const EdgeInsets.all(14),
                                                child: Row(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.all(8),
                                                      decoration: BoxDecoration(
                                                        color: color.withValues(alpha: 0.12),
                                                        borderRadius: BorderRadius.circular(9),
                                                      ),
                                                      child: Icon(_kindIcon(alert.kind), size: 19, color: color),
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                          Text(
                                                            alert.text,
                                                            style: TextStyle(
                                                              fontSize: 14,
                                                              fontWeight: FontWeight.w600,
                                                              color: textColor,
                                                              height: 1.4,
                                                            ),
                                                          ),
                                                          const SizedBox(height: 6),
                                                          Wrap(
                                                            spacing: 12,
                                                            runSpacing: 4,
                                                            children: [
                                                              if (alert.device != null && alert.device!.isNotEmpty)
                                                                Row(
                                                                  mainAxisSize: MainAxisSize.min,
                                                                  children: [
                                                                    Icon(Icons.memory_rounded, size: 13, color: secondary),
                                                                    const SizedBox(width: 4),
                                                                    Text(
                                                                      alert.device!,
                                                                      style: TextStyle(fontSize: 11.5, color: secondary),
                                                                    ),
                                                                  ],
                                                                ),
                                                              Row(
                                                                mainAxisSize: MainAxisSize.min,
                                                                children: [
                                                                  Icon(Icons.schedule_rounded, size: 13, color: secondary),
                                                                  const SizedBox(width: 4),
                                                                  Text(
                                                                    '${formatAddisAbabaTime(alert.ts)} (UTC+3) · ${formatRelativeTime(alert.ts)}',
                                                                    style: TextStyle(fontSize: 11.5, color: secondary),
                                                                  ),
                                                                ],
                                                              ),
                                                            ],
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const SizedBox(width: 10),
                                                    StatusPill(
                                                      label: _kindLabel(alert.kind),
                                                      color: color,
                                                      dense: true,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}
