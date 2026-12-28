import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../models/air_quality_models.dart';

class AlertsState {
  final bool isLoading;
  final String? error;
  final List<LocationModel> locations;
  final String locationId;
  final List<AlertModel> alerts;

  AlertsState({
    this.isLoading = false,
    this.error,
    this.locations = const [],
    this.locationId = '',
    this.alerts = const [],
  });

  AlertsState copyWith({
    bool? isLoading,
    String? error,
    List<LocationModel>? locations,
    String? locationId,
    List<AlertModel>? alerts,
  }) {
    return AlertsState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      locations: locations ?? this.locations,
      locationId: locationId ?? this.locationId,
      alerts: alerts ?? this.alerts,
    );
  }
}

class AlertsViewModel extends StateNotifier<AlertsState> {
  final Ref ref;

  AlertsViewModel(this.ref) : super(AlertsState()) {
    _initialize();
  }

  Future<void> _initialize() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final locations = await repo.getLocations();
      if (locations.isEmpty) {
        state = state.copyWith(isLoading: false, locations: const [], alerts: const []);
        return;
      }
      final selected = locations.any((l) => l.id == state.locationId)
          ? state.locationId
          : locations.first.id;
      state = state.copyWith(locations: locations, locationId: selected);
      await fetchAlerts();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void setLocation(String locationId) {
    if (locationId == state.locationId) return;
    state = state.copyWith(locationId: locationId, alerts: const []);
    fetchAlerts();
  }

  Future<void> refresh() => _initialize();

  Future<void> fetchAlerts() async {
    if (state.locationId.isEmpty) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final alerts = await repo.getAlerts(state.locationId, limit: 100);
      state = state.copyWith(isLoading: false, alerts: alerts, error: null);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final alertsViewModelProvider =
    StateNotifierProvider<AlertsViewModel, AlertsState>((ref) {
  return AlertsViewModel(ref);
});
