import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../models/air_quality_models.dart';

class CompareState {
  final bool isLoading;
  final String? error;
  final String timeRange; // '24h', '7d', '30d'
  final List<LocationModel> locations;
  final List<String> selectedLocationIds;
  final CompareResponseModel? compareData;

  CompareState({
    this.isLoading = false,
    this.error,
    this.timeRange = '24h',
    this.locations = const [],
    this.selectedLocationIds = const [],
    this.compareData,
  });

  CompareState copyWith({
    bool? isLoading,
    String? error,
    String? timeRange,
    List<LocationModel>? locations,
    List<String>? selectedLocationIds,
    CompareResponseModel? compareData,
    bool clearData = false,
  }) {
    return CompareState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      timeRange: timeRange ?? this.timeRange,
      locations: locations ?? this.locations,
      selectedLocationIds: selectedLocationIds ?? this.selectedLocationIds,
      compareData: clearData ? null : (compareData ?? this.compareData),
    );
  }
}

class CompareViewModel extends StateNotifier<CompareState> {
  final Ref ref;

  CompareViewModel(this.ref) : super(CompareState()) {
    _initialize();
  }

  Future<void> _initialize() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final locations = await repo.getLocations();
      final selected = locations.take(4).map((l) => l.id).toList();
      state = state.copyWith(locations: locations, selectedLocationIds: selected);
      if (selected.isEmpty) {
        state = state.copyWith(isLoading: false, clearData: true);
        return;
      }
      await fetchCompare();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void setTimeRange(String range) {
    if (range == state.timeRange) return;
    state = state.copyWith(timeRange: range, clearData: true);
    fetchCompare();
  }

  void toggleLocation(String id) {
    final selected = List<String>.from(state.selectedLocationIds);
    if (selected.contains(id)) {
      selected.remove(id);
    } else {
      if (selected.length >= 4) return;
      selected.add(id);
    }
    state = state.copyWith(selectedLocationIds: selected, clearData: true);
    fetchCompare();
  }

  Future<void> refresh() => _initialize();

  Future<void> fetchCompare() async {
    if (state.selectedLocationIds.isEmpty) {
      state = state.copyWith(isLoading: false, clearData: true, error: null);
      return;
    }
    state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final now = DateTime.now().toUtc();
      final from = switch (state.timeRange) {
        '24h' => now.subtract(const Duration(hours: 24)),
        '7d' => now.subtract(const Duration(days: 7)),
        _ => now.subtract(const Duration(days: 30)),
      };
      final bucket = state.timeRange == '30d' ? 'day' : 'hour';
      final data = await repo.compareLocations(
        locationIds: state.selectedLocationIds,
        from: from,
        to: now,
        bucket: bucket,
      );
      state = state.copyWith(isLoading: false, compareData: data, error: null);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final compareViewModelProvider =
    StateNotifierProvider<CompareViewModel, CompareState>((ref) {
  return CompareViewModel(ref);
});
