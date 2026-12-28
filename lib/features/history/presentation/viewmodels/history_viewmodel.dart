import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../models/air_quality_models.dart';

class HistoryState {
  final bool isLoading;
  final String? error;
  final List<LocationModel> locations;
  final String locationId;
  final String timeRange; // '1h', '24h', '7d'
  final List<ReadingModel> readings;

  HistoryState({
    this.isLoading = false,
    this.error,
    this.locations = const [],
    this.locationId = '',
    this.timeRange = '24h',
    this.readings = const [],
  });

  HistoryState copyWith({
    bool? isLoading,
    String? error,
    List<LocationModel>? locations,
    String? locationId,
    String? timeRange,
    List<ReadingModel>? readings,
  }) {
    return HistoryState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      locations: locations ?? this.locations,
      locationId: locationId ?? this.locationId,
      timeRange: timeRange ?? this.timeRange,
      readings: readings ?? this.readings,
    );
  }
}

class HistoryViewModel extends StateNotifier<HistoryState> {
  final Ref ref;

  HistoryViewModel(this.ref) : super(HistoryState()) {
    _initialize();
  }

  Future<void> _initialize() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final locations = await repo.getLocations();
      if (locations.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          locations: const [],
          readings: const [],
        );
        return;
      }
      final selected = locations.any((l) => l.id == state.locationId)
          ? state.locationId
          : locations.first.id;
      state = state.copyWith(locations: locations, locationId: selected);
      await fetchReadings();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void setLocation(String locationId) {
    if (locationId == state.locationId) return;
    state = state.copyWith(locationId: locationId, readings: const []);
    fetchReadings();
  }

  void setTimeRange(String range) {
    if (range == state.timeRange) return;
    state = state.copyWith(timeRange: range, readings: const []);
    fetchReadings();
  }

  Future<void> refresh() => _initialize();

  Future<void> fetchReadings() async {
    if (state.locationId.isEmpty) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final now = DateTime.now().toUtc();
      final from = switch (state.timeRange) {
        '1h' => now.subtract(const Duration(hours: 1)),
        '24h' => now.subtract(const Duration(hours: 24)),
        _ => now.subtract(const Duration(days: 7)),
      };
      // Longer ranges are resampled server-side so the chart covers the whole
      // period instead of being truncated to the newest N raw rows.
      final bucketSeconds = switch (state.timeRange) {
        '24h' => 900, // 15-minute buckets (~96 points)
        '7d' => 7200, // 2-hour buckets (~84 points)
        _ => null,
      };
      final limit = state.timeRange == '1h' ? 2000 : 500;
      final readings = await repo.getReadings(
        state.locationId,
        from: from,
        to: now,
        limit: limit,
        bucketSeconds: bucketSeconds,
      );
      state = state.copyWith(isLoading: false, readings: readings, error: null);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final historyViewModelProvider =
    StateNotifierProvider<HistoryViewModel, HistoryState>((ref) {
      return HistoryViewModel(ref);
    });
