import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/page_visibility.dart';
import '../../../../core/providers.dart';
import '../../../../models/air_quality_models.dart';

class OverviewState {
  final bool isLoading;
  final String? error;
  final List<LocationModel> locations;
  final Map<String, ReadingModel> readings;
  final Map<String, List<ReadingModel>> sparklines;
  final DateTime lastUpdated;

  OverviewState({
    this.isLoading = false,
    this.error,
    this.locations = const [],
    this.readings = const {},
    this.sparklines = const {},
    DateTime? lastUpdated,
  }) : lastUpdated = lastUpdated ?? DateTime.now();

  OverviewState copyWith({
    bool? isLoading,
    String? error,
    List<LocationModel>? locations,
    Map<String, ReadingModel>? readings,
    Map<String, List<ReadingModel>>? sparklines,
    DateTime? lastUpdated,
  }) {
    return OverviewState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      locations: locations ?? this.locations,
      readings: readings ?? this.readings,
      sparklines: sparklines ?? this.sparklines,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}

class OverviewViewModel extends StateNotifier<OverviewState> {
  final Ref ref;
  Timer? _timer;
  bool _disposed = false;

  OverviewViewModel(this.ref) : super(OverviewState()) {
    fetchData();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (isPageVisible()) fetchData(silent: true);
    });
    onPageVisibilityChanged((visible) {
      if (visible) fetchData(silent: true);
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> fetchData({bool silent = false}) async {
    if (!silent) state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final locations = await repo.getLocations();
      final now = DateTime.now().toUtc();
      final previousSparklines = state.sparklines;
      final readings = <String, ReadingModel>{};
      final sparklines = <String, List<ReadingModel>>{};

      await Future.wait(locations.map((loc) async {
        final hasDevice = loc.deviceId != null && loc.deviceId!.isNotEmpty;
        if (!hasDevice) {
          sparklines[loc.id] = const [];
          return;
        }
        final cachedHistory = previousSparklines[loc.id];
        final needsHistory = !silent || cachedHistory == null || cachedHistory.isEmpty;

        ReadingModel? latest;
        try {
          latest = await repo.getLatestReading(loc.id);
        } catch (_) {
          latest = null;
        }
        if (latest != null) readings[loc.id] = latest;

        if (needsHistory) {
          try {
            sparklines[loc.id] = await repo.getReadings(
              loc.id,
              from: now.subtract(const Duration(hours: 24)),
              to: now,
              limit: 32,
            );
          } catch (_) {
            sparklines[loc.id] = cachedHistory ?? const [];
          }
        } else {
          sparklines[loc.id] = cachedHistory;
        }
      }));

      if (_disposed) return;
      state = state.copyWith(
        isLoading: false,
        locations: locations,
        readings: readings,
        sparklines: sparklines,
        lastUpdated: DateTime.now(),
        error: null,
      );
    } catch (e) {
      if (_disposed) return;
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

final overviewViewModelProvider =
    StateNotifierProvider<OverviewViewModel, OverviewState>((ref) {
  return OverviewViewModel(ref);
});
