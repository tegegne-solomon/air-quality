import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../../app/theme.dart';
import '../../../../core/constants.dart';
import '../../../../core/idw.dart';
import '../../../../core/page_visibility.dart';
import '../../../../core/providers.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../models/air_quality_models.dart';
import '../viewmodels/locations_viewmodel.dart';

const _locationTypes = <String>[
  'Residential',
  'Market / commercial',
  'Industrial',
  'Roadside / traffic',
  'Campus / institutional',
  'Park / green',
  'Other',
];

class LocationsView extends ConsumerStatefulWidget {
  const LocationsView({super.key});

  @override
  ConsumerState<LocationsView> createState() => _LocationsViewState();
}

class _LocationsViewState extends ConsumerState<LocationsView> {
  final TextEditingController _searchController = TextEditingController();
  final MapController _mapController = MapController();
  bool _searchWorldwide = false;
  bool _showHeatmap = true;
  Timer? _liveTimer;
  LatLng _mapCenter = const LatLng(9.018, 38.725);
  double _mapZoom = 12.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(locationsViewModelProvider.notifier).refreshReadings();
    });
    _liveTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && isPageVisible()) {
        ref.read(locationsViewModelProvider.notifier).refreshReadings();
      }
    });
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _moveMap(double lat, double lng, {double zoom = 15.5}) {
    final target = LatLng(lat, lng);
    setState(() {
      _mapCenter = target;
      _mapZoom = zoom;
    });
    try {
      _mapController.move(target, zoom);
    } catch (_) {
      // Map may not be attached yet; initial options will use the updated center.
    }
  }

  void _showAdminDialog() {
    final currentKey = ref.read(adminKeyProvider) ?? '';
    final controller = TextEditingController(text: currentKey);
    final messenger = ScaffoldMessenger.of(context);
    String? error;
    var busy = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> save() async {
            setDialogState(() {
              busy = true;
              error = null;
            });
            final message = await ref
                .read(locationsViewModelProvider.notifier)
                .authenticateAdmin(controller.text);
            if (!ctx.mounted) return;
            if (message == null) {
              Navigator.pop(ctx);
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('Admin access granted for this session.'),
                ),
              );
            } else {
              setDialogState(() {
                busy = false;
                error = message;
              });
            }
          }

          return AlertDialog(
            title: const Text('Admin access'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'The admin key unlocks editing/deleting locations and device management. '
                    'It is kept in memory only and is cleared when you reload the app.',
                    style: TextStyle(fontSize: 13, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    obscureText: true,
                    autofocus: true,
                    onSubmitted: (_) => busy ? null : save(),
                    decoration: const InputDecoration(
                      labelText: 'Admin key',
                      prefixIcon: Icon(Icons.key_outlined, size: 18),
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (currentKey.isNotEmpty)
                TextButton(
                  onPressed: busy
                      ? null
                      : () {
                          ref
                              .read(locationsViewModelProvider.notifier)
                              .clearAdminKey();
                          Navigator.pop(ctx);
                          messenger.showSnackBar(
                            const SnackBar(content: Text('Admin key cleared.')),
                          );
                        },
                  child: const Text('Clear key'),
                ),
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: busy ? null : save,
                child: Text(busy ? 'Checking…' : 'Unlock'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() => controller.dispose());
  }

  void _showDevicesDialog() {
    showDialog<void>(context: context, builder: (_) => const _DevicesDialog());
  }

  void _showAddDialog({LatLng? initialLatLng, String? suggestedName}) {
    final nameCtrl = TextEditingController(text: suggestedName ?? '');
    final descCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final latCtrl = TextEditingController(
      text: (initialLatLng?.latitude ?? 9.018).toStringAsFixed(5),
    );
    final lngCtrl = TextEditingController(
      text: (initialLatLng?.longitude ?? 38.725).toStringAsFixed(5),
    );
    final honeypotCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    final isMock = ref.read(useMockProvider);
    String type = 'Residential';
    String? formError;
    var busy = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submit() async {
            final lat = double.tryParse(latCtrl.text.trim());
            final lng = double.tryParse(lngCtrl.text.trim());
            if (lat == null || lng == null) {
              setDialogState(
                () =>
                    formError = 'Latitude and longitude must be valid numbers.',
              );
              return;
            }
            setDialogState(() {
              busy = true;
              formError = null;
            });
            final errorMsg = await ref
                .read(locationsViewModelProvider.notifier)
                .addLocationPublic(
                  name: nameCtrl.text,
                  type: type,
                  description: descCtrl.text,
                  notes: notesCtrl.text,
                  lat: lat,
                  lng: lng,
                  honeypot: honeypotCtrl.text,
                );
            if (!ctx.mounted) return;
            if (errorMsg == null) {
              Navigator.pop(ctx);
              _moveMap(lat, lng, zoom: 14.5);
              messenger.showSnackBar(
                const SnackBar(content: Text('Location added successfully.')),
              );
            } else {
              setDialogState(() {
                busy = false;
                formError = errorMsg;
              });
            }
          }

          return AlertDialog(
            title: const Text('Add monitoring location'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMock
                          ? 'Mock mode: locations are stored in this browser only.'
                          : 'New locations are saved to the shared backend and visible to everyone.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(
                          ctx,
                        ).colorScheme.onSurface.withValues(alpha: 0.62),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (formError != null) ...[
                      ErrorBanner(message: formError!),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: nameCtrl,
                      autofocus: suggestedName == null,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Name (2–60 characters)',
                        prefixIcon: Icon(Icons.place_outlined, size: 18),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('add-type-$type'),
                      initialValue: type,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Location type',
                        prefixIcon: Icon(Icons.category_outlined, size: 18),
                      ),
                      items: _locationTypes
                          .map(
                            (t) => DropdownMenuItem(value: t, child: Text(t)),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) setDialogState(() => type = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional, max 300 chars)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText:
                            'Surrounding notes (traffic, sources, green cover; max 500 chars)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: latCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Latitude (-90 to 90)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: lngCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Longitude (-180 to 180)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Honeypot field for bots; hidden from real users.
                    Offstage(
                      child: TextField(
                        controller: honeypotCtrl,
                        autofocus: false,
                        decoration: const InputDecoration(labelText: 'Website'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: busy ? null : submit,
                child: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Add location'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      descCtrl.dispose();
      notesCtrl.dispose();
      latCtrl.dispose();
      lngCtrl.dispose();
      honeypotCtrl.dispose();
    });
  }

  void _showLocationDetail(LocationModel loc, ReadingModel? reading) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Expanded(child: Text(loc.name)),
            if (reading != null) ...[
              StatusPill(
                label: airQualityStatusLabel(reading.status),
                color: AppColors.statusColor(reading.status, isDark: isDark),
                dense: true,
              ),
              const SizedBox(width: 6),
            ],
            StatusPill(
              label: loc.online ? 'Online' : 'Offline',
              color: loc.online
                  ? (isDark ? AppColors.goodDark : AppColors.goodLight)
                  : AppColors.offline,
              dense: true,
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (reading != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        _detailRow(
                          'Temperature',
                          reading.temperatureC != null
                              ? '${reading.temperatureC!.toStringAsFixed(1)} °C'
                              : '—',
                          secondary,
                          textColor,
                        ),
                        _detailRow(
                          'Humidity',
                          reading.humidityPct != null
                              ? '${reading.humidityPct!.toStringAsFixed(1)} %'
                              : '—',
                          secondary,
                          textColor,
                        ),
                        _detailRow(
                          'Gas (MQ135)',
                          reading.gasRaw != null
                              ? '${reading.gasRaw} ADC'
                              : '—',
                          secondary,
                          textColor,
                        ),
                        _detailRow(
                          'Dust',
                          reading.dustPcs != null
                              ? '${reading.dustPcs!.toStringAsFixed(0)} pcs/0.01 cf'
                              : '—',
                          secondary,
                          textColor,
                        ),
                        _detailRow(
                          'Device health',
                          deviceStatusLabel(reading.deviceStatus),
                          secondary,
                          textColor,
                        ),
                        _detailRow(
                          'Reading time',
                          '${formatRelativeTime(reading.timestamp)} (${formatAddisAbabaTime(reading.timestamp, pattern: 'HH:mm:ss')})',
                          secondary,
                          textColor,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ] else ...[
                  Text(
                    loc.online
                        ? 'Waiting for the first reading from this station.'
                        : 'This station is offline or has no linked device.',
                    style: TextStyle(fontSize: 12.5, color: secondary),
                  ),
                  const SizedBox(height: 10),
                ],
                _detailRow('Type', loc.type, secondary, textColor),
                _detailRow(
                  'Device',
                  loc.deviceId ?? 'No device linked',
                  secondary,
                  textColor,
                ),
                _detailRow(
                  'Coordinates',
                  '${loc.lat.toStringAsFixed(5)}, ${loc.lng.toStringAsFixed(5)}',
                  secondary,
                  textColor,
                ),
                _detailRow(
                  'Last seen',
                  loc.lastSeen == null
                      ? 'Never reported'
                      : '${formatRelativeTime(loc.lastSeen)} (${formatAddisAbabaTime(loc.lastSeen!)})',
                  secondary,
                  textColor,
                ),
                if (loc.description.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Description',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    loc.description,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: textColor,
                    ),
                  ),
                ],
                if (loc.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Surrounding notes',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    loc.notes,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: textColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          TextButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              context.go(
                '/analysis?location_ids=${Uri.encodeComponent(loc.id)}',
              );
            },
            icon: const Icon(Icons.auto_awesome_outlined, size: 16),
            label: const Text('AI analysis'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              context.go('/history?location_id=${Uri.encodeComponent(loc.id)}');
            },
            icon: const Icon(Icons.show_chart_rounded, size: 16),
            label: const Text('View history'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(
    String label,
    String value,
    Color secondary,
    Color textColor,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 13, color: textColor),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteLocation(LocationModel loc) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete location?'),
        content: Text(
          'Delete "${loc.name}"? Its device will be unlinked. Existing readings and alerts stay in the database.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final error = await ref
        .read(locationsViewModelProvider.notifier)
        .deleteLocation(loc.id);
    if (error == null) {
      messenger.showSnackBar(SnackBar(content: Text('Deleted "${loc.name}".')));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }

  Future<void> _showEditDialog(LocationModel loc) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditLocationDialog(location: loc),
    );
    if (saved == true && mounted) {
      messenger.showSnackBar(SnackBar(content: Text('Updated "${loc.name}".')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(locationsViewModelProvider);
    final notifier = ref.read(locationsViewModelProvider.notifier);
    final adminKey = ref.watch(adminKeyProvider);
    final isAdmin = adminKey != null && adminKey.isNotEmpty;
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final width = MediaQuery.of(context).size.width;

    return Padding(
      padding: EdgeInsets.all(width < 600 ? 16 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final titleBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Locations',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Search places, pin monitoring stations on the map and manage sensor nodes.',
                    style: TextStyle(fontSize: 13, color: secondary),
                  ),
                ],
              );
              final actions = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (isAdmin)
                    OutlinedButton.icon(
                      onPressed: _showDevicesDialog,
                      icon: const Icon(Icons.memory_rounded, size: 17),
                      label: const Text('Devices'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _showAdminDialog,
                    icon: Icon(
                      isAdmin
                          ? Icons.lock_open_rounded
                          : Icons.lock_outline_rounded,
                      size: 17,
                    ),
                    label: Text(isAdmin ? 'Admin active' : 'Admin login'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _showAddDialog(),
                    icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                    label: const Text('Add location'),
                  ),
                ],
              );
              if (constraints.maxWidth >= 760) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: titleBlock),
                    const SizedBox(width: 12),
                    actions,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [titleBlock, const SizedBox(height: 12), actions],
              );
            },
          ),
          const SizedBox(height: 14),
          _buildSearchCard(context, state, notifier, secondary),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 980;
                final mapCard = _buildMapCard(context, state);
                final listCard = _buildLocationsCard(
                  context,
                  state,
                  notifier,
                  isAdmin,
                );
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: mapCard),
                      const SizedBox(width: 16),
                      Expanded(flex: 4, child: listCard),
                    ],
                  );
                }
                return Column(
                  children: [
                    SizedBox(
                      height: constraints.maxHeight.isFinite
                          ? (constraints.maxHeight * 0.42).clamp(150.0, 300.0)
                          : 240,
                      child: mapCard,
                    ),
                    const SizedBox(height: 12),
                    Expanded(child: listCard),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchCard(
    BuildContext context,
    LocationsState state,
    LocationsViewModel notifier,
    Color secondary,
  ) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final isNoResults = state.searchError?.startsWith('No places') ?? false;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (value) {
                      if (!state.isSearching) {
                        notifier.searchPlaces(
                          value,
                          searchWorldwide: _searchWorldwide,
                        );
                      }
                    },
                    decoration: const InputDecoration(
                      hintText:
                          'Search for a place (e.g. Merkato, Addis Ababa)',
                      prefixIcon: Icon(Icons.search_rounded, size: 19),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: state.isSearching
                      ? null
                      : () => notifier.searchPlaces(
                          _searchController.text,
                          searchWorldwide: _searchWorldwide,
                        ),
                  child: state.isSearching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Search'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  height: 32,
                  width: 32,
                  child: Checkbox(
                    value: _searchWorldwide,
                    onChanged: (value) {
                      setState(() => _searchWorldwide = value ?? false);
                    },
                  ),
                ),
                GestureDetector(
                  onTap: () =>
                      setState(() => _searchWorldwide = !_searchWorldwide),
                  child: Text(
                    'Search worldwide',
                    style: TextStyle(fontSize: 12, color: secondary),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    'Defaults to Ethiopia · geocoding via backend (OpenStreetMap)',
                    style: TextStyle(fontSize: 11.5, color: secondary),
                  ),
                ),
              ],
            ),
            if (state.searchError != null) ...[
              const SizedBox(height: 4),
              Text(
                state.searchError!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: isNoResults ? secondary : theme.colorScheme.error,
                ),
              ),
            ],
            if (state.searchResults.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                constraints: const BoxConstraints(maxHeight: 132),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.dividerTheme.color ?? const Color(0xFFE2E8F0),
                  ),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: state.searchResults.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: (theme.dividerTheme.color ?? const Color(0xFFE2E8F0))
                        .withValues(alpha: 0.7),
                  ),
                  itemBuilder: (context, index) {
                    final place = state.searchResults[index];
                    return InkWell(
                      onTap: () {
                        _moveMap(place.lat, place.lng);
                        notifier.clearSearchResults();
                        final shortName = place.displayName
                            .split(',')
                            .first
                            .trim();
                        _showAddDialog(
                          initialLatLng: LatLng(place.lat, place.lng),
                          suggestedName: shortName.isEmpty ? null : shortName,
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.place_outlined,
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                place.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: textColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Use',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMapCard(BuildContext context, LocationsState state) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final borderColor = theme.dividerTheme.color ?? const Color(0xFFE2E8F0);
    final cardColor = theme.colorScheme.surface.withValues(alpha: 0.92);

    final dustSamples = <IdwSample>[];
    for (final loc in state.locations) {
      final dust = state.readings[loc.id]?.dustPcs;
      if (loc.online && dust != null) {
        dustSamples.add(IdwSample(lat: loc.lat, lng: loc.lng, value: dust));
      }
    }
    final canShowHeatmap = dustSamples.length >= 3;
    final idwGrid = _showHeatmap && canShowHeatmap
        ? computeIdwGrid(samples: dustSamples, gridSize: 18, paddingDeg: 0.03)
        : const IdwGrid();

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _mapCenter,
              initialZoom: _mapZoom,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
              onTap: (tapPosition, latLng) =>
                  _showAddDialog(initialLatLng: latLng),
            ),
            children: [
              TileLayer(
                urlTemplate: AppConstants.osmTileUrl,
                userAgentPackageName: 'com.example.air_quality_monitor',
              ),
              if (!idwGrid.isEmpty)
                CircleLayer(
                  circles: idwGrid.cells.map((cell) {
                    final status = AirQualityThresholds.statusFor(
                      dustPcs: cell.value,
                    );
                    final color = AppColors.statusColor(status, isDark: isDark);
                    return CircleMarker(
                      point: LatLng(cell.lat, cell.lng),
                      radius: idwGrid.radiusMeters,
                      useRadiusInMeter: true,
                      color: color.withValues(alpha: 0.24),
                      borderStrokeWidth: 0,
                      borderColor: Colors.transparent,
                    );
                  }).toList(),
                ),
              MarkerLayer(
                markers: state.locations.map((loc) {
                  final reading = state.readings[loc.id];
                  final markerColor = !loc.online
                      ? AppColors.offline
                      : (reading != null
                            ? AppColors.statusColor(
                                reading.status,
                                isDark: isDark,
                              )
                            : (isDark
                                  ? AppColors.darkAccent
                                  : AppColors.lightAccent));
                  final statusLabel = !loc.online
                      ? 'offline'
                      : (reading != null
                            ? airQualityStatusLabel(
                                reading.status,
                              ).toLowerCase()
                            : 'no reading yet');
                  return Marker(
                    point: LatLng(loc.lat, loc.lng),
                    width: 44,
                    height: 44,
                    child: Tooltip(
                      message: '${loc.name} · $statusLabel',
                      child: GestureDetector(
                        onTap: () => _showLocationDetail(loc, reading),
                        child: Icon(
                          Icons.location_on_rounded,
                          color: markerColor,
                          size: 38,
                          shadows: const [
                            Shadow(
                              color: Color(0x55000000),
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              RichAttributionWidget(
                attributions: [
                  TextSourceAttribution(AppConstants.osmAttribution),
                ],
              ),
            ],
          ),
          Positioned(
            top: 10,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.touch_app_outlined,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Tap the map to add a location',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Material(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _showHeatmap = !_showHeatmap),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showHeatmap
                                ? Icons.layers_rounded
                                : Icons.layers_clear_outlined,
                            size: 14,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'IDW dust',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _showHeatmap
                                ? Icons.toggle_on_rounded
                                : Icons.toggle_off_outlined,
                            size: 18,
                            color: _showHeatmap
                                ? theme.colorScheme.primary
                                : textColor.withValues(alpha: 0.45),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (state.weather != null) ...[
                  const SizedBox(height: 6),
                  _WindBadge(weather: state.weather!, isDark: isDark),
                ],
              ],
            ),
          ),
          if (_showHeatmap && canShowHeatmap)
            Positioned(
              left: 10,
              bottom: 10,
              child: _HeatmapLegend(isDark: isDark),
            ),
          if (_showHeatmap && !canShowHeatmap)
            Positioned(
              left: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: Text(
                  'IDW surface needs 3+ online stations (${dustSamples.length} now)',
                  style: TextStyle(fontSize: 11, color: secondary),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLocationsCard(
    BuildContext context,
    LocationsState state,
    LocationsViewModel notifier,
    bool isAdmin,
  ) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);

    Widget content;
    if (state.isLoading && state.locations.isEmpty) {
      content = const Center(child: CircularProgressIndicator(strokeWidth: 2));
    } else if (state.error != null && state.locations.isEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ErrorBanner(
            message: state.error!,
            onRetry: () => notifier.fetchLocations(),
          ),
        ),
      );
    } else if (state.locations.isEmpty) {
      content = const EmptyState(
        icon: Icons.location_off_outlined,
        title: 'No locations yet',
        message:
            'Search for a place or tap the map to add the first monitoring station.',
      );
    } else {
      content = ListView.separated(
        padding: EdgeInsets.zero,
        itemCount: state.locations.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final loc = state.locations[index];
          return _LocationTile(
            location: loc,
            isAdmin: isAdmin,
            onTap: () => _showLocationDetail(loc, state.readings[loc.id]),
            onEdit: () => _showEditDialog(loc),
            onDelete: () => _confirmDeleteLocation(loc),
          );
        },
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Monitored locations',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${state.locations.length}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: secondary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Reload locations',
                  onPressed: state.isLoading
                      ? null
                      : () => notifier.fetchLocations(silent: true),
                  icon: state.isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 19),
                ),
              ],
            ),
            if (state.error != null && state.locations.isNotEmpty) ...[
              const SizedBox(height: 8),
              ErrorBanner(
                message: state.error!,
                onRetry: () => notifier.fetchLocations(silent: true),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }
}

class _WindBadge extends StatelessWidget {
  final WeatherModel weather;
  final bool isDark;

  const _WindBadge({required this.weather, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.colorScheme.onSurface.withValues(alpha: 0.62);
    final sourceLabel = weather.source == 'mock' ? 'mock' : 'Open-Meteo';
    return Tooltip(
      message:
          'Arrow points downwind. Wind from ${weather.compassLabel} (${weather.windDirectionDeg.round()}°), ${weather.windSpeedKmh.toStringAsFixed(0)} km/h · $sourceLabel',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: theme.dividerTheme.color ?? const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.rotate(
              angle: weather.downwindArrowRadians,
              child: Icon(
                Icons.arrow_upward_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Wind ${weather.windSpeedKmh.toStringAsFixed(0)} km/h',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  'From ${weather.compassLabel} · $sourceLabel',
                  style: TextStyle(fontSize: 10, color: secondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeatmapLegend extends StatelessWidget {
  final bool isDark;

  const _HeatmapLegend({required this.isDark});

  Widget _item(BuildContext context, String label, Color color) {
    final secondary = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.62);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 10.5, color: secondary)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final good = AppColors.statusColor(AirQualityStatus.good, isDark: isDark);
    final moderate = AppColors.statusColor(
      AirQualityStatus.moderate,
      isDark: isDark,
    );
    final poor = AppColors.statusColor(AirQualityStatus.poor, isDark: isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.dividerTheme.color ?? const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'IDW dust · relative latest',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 9,
            runSpacing: 2,
            children: [
              _item(
                context,
                'Good ≤${AirQualityThresholds.dustModerate.toStringAsFixed(0)}',
                good,
              ),
              _item(
                context,
                'Moderate ≤${AirQualityThresholds.dustPoor.toStringAsFixed(0)}',
                moderate,
              ),
              _item(context, 'Poor', poor),
            ],
          ),
        ],
      ),
    );
  }
}

class _LocationTile extends StatelessWidget {
  final LocationModel location;
  final bool isAdmin;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _LocationTile({
    required this.location,
    required this.isAdmin,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final border = theme.dividerTheme.color ?? const Color(0xFFE2E8F0);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border.withValues(alpha: 0.85)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: location.online
                          ? (isDark ? AppColors.goodDark : AppColors.goodLight)
                          : AppColors.offline,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      location.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: textColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    location.online ? 'Online' : 'Offline',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: location.online
                          ? (isDark ? AppColors.goodDark : AppColors.goodLight)
                          : secondary,
                    ),
                  ),
                  if (isAdmin)
                    PopupMenuButton<String>(
                      tooltip: 'Location actions',
                      padding: EdgeInsets.zero,
                      iconSize: 19,
                      icon: Icon(Icons.more_vert_rounded, color: secondary),
                      onSelected: (value) {
                        if (value == 'edit') onEdit();
                        if (value == 'delete') onDelete();
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(Icons.edit_outlined, size: 17),
                              SizedBox(width: 8),
                              Text('Edit / link device'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 17,
                                color: Color(0xFFB91C1C),
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Delete',
                                style: TextStyle(color: Color(0xFFB91C1C)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  else
                    const SizedBox(width: 8),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 16, right: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 2),
                    Text(
                      '${location.type} · ${location.lat.toStringAsFixed(4)}, ${location.lng.toStringAsFixed(4)}',
                      style: TextStyle(fontSize: 12, color: secondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (location.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        location.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: secondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.memory_rounded,
                              size: 13,
                              color: secondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              location.deviceId ?? 'No device linked',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: secondary,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 13,
                              color: secondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              location.lastSeen == null
                                  ? 'No readings yet'
                                  : 'Seen ${formatRelativeTime(location.lastSeen)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: secondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditLocationDialog extends ConsumerStatefulWidget {
  final LocationModel location;

  const _EditLocationDialog({required this.location});

  @override
  ConsumerState<_EditLocationDialog> createState() =>
      _EditLocationDialogState();
}

class _EditLocationDialogState extends ConsumerState<_EditLocationDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
  late String _type;
  late String _deviceId;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final loc = widget.location;
    _nameCtrl = TextEditingController(text: loc.name);
    _descCtrl = TextEditingController(text: loc.description);
    _notesCtrl = TextEditingController(text: loc.notes);
    _latCtrl = TextEditingController(text: loc.lat.toStringAsFixed(5));
    _lngCtrl = TextEditingController(text: loc.lng.toStringAsFixed(5));
    _type = _locationTypes.contains(loc.type) ? loc.type : 'Other';
    _deviceId = loc.deviceId ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(locationsViewModelProvider.notifier).fetchDevices(silent: true);
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _notesCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final lat = double.tryParse(_latCtrl.text.trim());
    final lng = double.tryParse(_lngCtrl.text.trim());
    if (lat == null || lng == null) {
      setState(() => _error = 'Latitude and longitude must be valid numbers.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final loc = widget.location;
    final updated = LocationModel(
      id: loc.id,
      name: _nameCtrl.text.trim(),
      type: _type,
      description: _descCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      lat: lat,
      lng: lng,
      deviceId: loc.deviceId,
      online: loc.online,
      lastSeen: loc.lastSeen,
    );
    final error = await ref
        .read(locationsViewModelProvider.notifier)
        .updateLocationDetails(updated, deviceId: _deviceId);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(locationsViewModelProvider);
    final theme = Theme.of(context);
    final secondary = theme.colorScheme.onSurface.withValues(alpha: 0.62);
    final deviceIds = state.devices.map((d) => d.id).toSet();
    final selectedDevice = _deviceId.isEmpty || deviceIds.contains(_deviceId)
        ? _deviceId
        : '';

    return AlertDialog(
      title: Text('Edit ${widget.location.name}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) ...[
                ErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Name (2–60 characters)',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('edit-type-$_type'),
                initialValue: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Location type'),
                items: _locationTypes
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _type = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional, max 300 chars)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Surrounding notes (max 500 chars)',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _latCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Latitude'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _lngCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Longitude'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'edit-device-$selectedDevice-${state.devices.length}',
                ),
                initialValue: selectedDevice,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Linked sensor device',
                  helperText: state.isLoadingDevices
                      ? 'Loading devices…'
                      : null,
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Not linked')),
                  for (final device in state.devices)
                    DropdownMenuItem(
                      value: device.id,
                      child: Text(
                        device.locationId != null &&
                                device.locationId != widget.location.id &&
                                device.locationName != null
                            ? '${device.id} (currently ${device.locationName})'
                            : device.id,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _deviceId = value);
                },
              ),
              const SizedBox(height: 6),
              Text(
                state.devices.isEmpty && !state.isLoadingDevices
                    ? 'No devices registered yet. Close this dialog and open Devices to register one.'
                    : 'A device can only feed one location; linking it here detaches it from any other location.',
                style: TextStyle(fontSize: 11.5, color: secondary, height: 1.4),
              ),
              if (state.devicesError != null) ...[
                const SizedBox(height: 6),
                Text(
                  state.devicesError!,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save changes'),
        ),
      ],
    );
  }
}

class _DevicesDialog extends ConsumerStatefulWidget {
  const _DevicesDialog();

  @override
  ConsumerState<_DevicesDialog> createState() => _DevicesDialogState();
}

class _DevicesDialogState extends ConsumerState<_DevicesDialog> {
  final TextEditingController _idCtrl = TextEditingController();
  final TextEditingController _keyCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  DeviceRegistrationResult? _lastRegistered;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(locationsViewModelProvider.notifier).fetchDevices(silent: true);
    });
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final response = await ref
        .read(locationsViewModelProvider.notifier)
        .registerDevice(id: _idCtrl.text, key: _keyCtrl.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = response.error;
      if (response.result != null) {
        _lastRegistered = response.result;
        _idCtrl.clear();
        _keyCtrl.clear();
      }
    });
  }

  Future<void> _delete(String deviceId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete device?'),
        content: Text(
          'Remove "$deviceId"? Its location link is cleared and the node can no longer post readings. '
          'Existing readings and alerts are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final error = await ref
        .read(locationsViewModelProvider.notifier)
        .deleteDevice(deviceId);
    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
    } else if (_lastRegistered?.id == deviceId) {
      setState(() => _lastRegistered = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(locationsViewModelProvider);
    final notifier = ref.read(locationsViewModelProvider.notifier);
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final secondary = textColor.withValues(alpha: 0.62);
    final border = theme.dividerTheme.color ?? const Color(0xFFE2E8F0);

    return AlertDialog(
      title: const Text('Sensor devices'),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Register ESP32 sensor nodes and review which location each feeds. '
                'Device keys are stored hashed and shown only once at registration.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: secondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _idCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Device ID',
                        hintText: 'ESP32-MERKATO',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: TextField(
                      controller: _keyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Device key (blank = generate)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _busy ? null : _register,
                    child: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Register'),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                ErrorBanner(message: _error!),
              ],
              if (_lastRegistered != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline_rounded,
                            size: 17,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _lastRegistered!.key == null
                                  ? 'Saved device "${_lastRegistered!.id}".'
                                  : 'Registered "${_lastRegistered!.id}". Copy this key now — it is not shown again.',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_lastRegistered!.key != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                _lastRegistered!.key!,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy key',
                              icon: const Icon(Icons.copy_rounded, size: 17),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: _lastRegistered!.key!),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Device key copied.'),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Registered devices',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: state.isLoadingDevices
                        ? null
                        : () => notifier.fetchDevices(),
                    icon: state.isLoadingDevices
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
              if (state.devicesError != null) ...[
                const SizedBox(height: 6),
                Text(
                  state.devicesError!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              if (state.isLoadingDevices && state.devices.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else if (state.devices.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: border),
                  ),
                  child: Text(
                    'No devices registered yet. Register a node above, then link it to a location from the location menu → Edit.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: secondary,
                      height: 1.45,
                    ),
                  ),
                )
              else
                for (final device in state.devices)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.memory_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                device.id,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: textColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                device.locationName != null
                                    ? 'Feeds ${device.locationName}'
                                    : 'Not linked to a location',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete device',
                          onPressed: () => _delete(device.id),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
