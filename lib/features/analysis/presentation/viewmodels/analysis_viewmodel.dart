import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../models/air_quality_models.dart';

class AnalysisState {
  final bool isLoading;
  final String? error;
  final List<LocationModel> locations;
  final List<String> selectedLocationIds;
  final String timeRange; // '24h', '7d', '30d'
  final AnalysisModel? analysis;

  AnalysisState({
    this.isLoading = false,
    this.error,
    this.locations = const [],
    this.selectedLocationIds = const [],
    this.timeRange = '7d',
    this.analysis,
  });

  AnalysisState copyWith({
    bool? isLoading,
    String? error,
    List<LocationModel>? locations,
    List<String>? selectedLocationIds,
    String? timeRange,
    AnalysisModel? analysis,
    bool clearAnalysis = false,
  }) {
    return AnalysisState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      locations: locations ?? this.locations,
      selectedLocationIds: selectedLocationIds ?? this.selectedLocationIds,
      timeRange: timeRange ?? this.timeRange,
      analysis: clearAnalysis ? null : (analysis ?? this.analysis),
    );
  }
}

class AnalysisViewModel extends StateNotifier<AnalysisState> {
  final Ref ref;
  final Map<String, AnalysisModel> _cache = {};

  AnalysisViewModel(this.ref) : super(AnalysisState()) {
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final locations = await repo.getLocations();
      final selected = state.selectedLocationIds
          .where((id) => locations.any((l) => l.id == id))
          .toList();
      state = state.copyWith(
        locations: locations,
        selectedLocationIds: selected.isEmpty
            ? locations.take(4).map((l) => l.id).toList()
            : selected,
      );
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> reloadLocations() async {
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final locations = await repo.getLocations();
      final selected = state.selectedLocationIds
          .where((id) => locations.any((l) => l.id == id))
          .toList();
      state = state.copyWith(
        locations: locations,
        selectedLocationIds: selected.isEmpty
            ? locations.take(4).map((l) => l.id).toList()
            : selected,
      );
    } catch (_) {
      // Keep the existing location list.
    }
  }

  void setSelectedLocations(List<String> ids) {
    state = state.copyWith(
      selectedLocationIds: ids.take(4).toList(),
      clearAnalysis: true,
      error: null,
    );
  }

  void toggleLocation(String id) {
    final selected = List<String>.from(state.selectedLocationIds);
    if (selected.contains(id)) {
      selected.remove(id);
    } else {
      if (selected.length >= 4) return;
      selected.add(id);
    }
    state = state.copyWith(
      selectedLocationIds: selected,
      clearAnalysis: true,
      error: null,
    );
  }

  void setTimeRange(String range) {
    if (range == state.timeRange) return;
    state = state.copyWith(timeRange: range, clearAnalysis: true, error: null);
  }

  String _cacheKey(List<String> ids, String range) {
    final sorted = [...ids]..sort();
    return '${sorted.join('_')}_$range';
  }

  Future<void> generateAnalysis({bool forceRegenerate = false}) async {
    if (state.selectedLocationIds.isEmpty) {
      state = state.copyWith(error: 'Select at least one location to analyze.');
      return;
    }
    final cacheKey = _cacheKey(state.selectedLocationIds, state.timeRange);
    if (!forceRegenerate && _cache.containsKey(cacheKey)) {
      state = state.copyWith(analysis: _cache[cacheKey], isLoading: false, error: null);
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
      final analysis = await repo.getAnalysis(
        locationIds: state.selectedLocationIds,
        from: from,
        to: now,
      );
      _cache[cacheKey] = analysis;
      state = state.copyWith(isLoading: false, analysis: analysis, error: null);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final analysisViewModelProvider =
    StateNotifierProvider<AnalysisViewModel, AnalysisState>((ref) {
  return AnalysisViewModel(ref);
});
