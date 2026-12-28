import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers.dart';
import '../../../../models/air_quality_models.dart';

class LocationsState {
  final bool isLoading;
  final String? error;
  final List<LocationModel> locations;
  final List<GeocodeModel> searchResults;
  final bool isSearching;
  final String? searchError;
  final DateTime? lastSubmissionTime;
  final Map<String, ReadingModel> readings;
  final WeatherModel? weather;

  // Admin-only device management state.
  final List<DeviceModel> devices;
  final bool isLoadingDevices;
  final String? devicesError;

  LocationsState({
    this.isLoading = false,
    this.error,
    this.locations = const [],
    this.searchResults = const [],
    this.isSearching = false,
    this.searchError,
    this.lastSubmissionTime,
    this.readings = const {},
    this.weather,
    this.devices = const [],
    this.isLoadingDevices = false,
    this.devicesError,
  });

  LocationsState copyWith({
    bool? isLoading,
    String? error,
    List<LocationModel>? locations,
    List<GeocodeModel>? searchResults,
    bool? isSearching,
    String? searchError,
    DateTime? lastSubmissionTime,
    Map<String, ReadingModel>? readings,
    WeatherModel? weather,
    List<DeviceModel>? devices,
    bool? isLoadingDevices,
    String? devicesError,
  }) {
    return LocationsState(
      isLoading: isLoading ?? this.isLoading,
      error: error,
      locations: locations ?? this.locations,
      searchResults: searchResults ?? this.searchResults,
      isSearching: isSearching ?? this.isSearching,
      searchError: searchError,
      lastSubmissionTime: lastSubmissionTime ?? this.lastSubmissionTime,
      readings: readings ?? this.readings,
      weather: weather ?? this.weather,
      devices: devices ?? this.devices,
      isLoadingDevices: isLoadingDevices ?? this.isLoadingDevices,
      devicesError: devicesError,
    );
  }
}

class LocationsViewModel extends StateNotifier<LocationsState> {
  final Ref ref;

  LocationsViewModel(this.ref) : super(LocationsState()) {
    fetchLocations();
  }

  String _friendly(Object error) =>
      error.toString().replaceFirst('Exception: ', '');

  Future<void> fetchLocations({bool silent = false}) async {
    if (!silent) state = state.copyWith(isLoading: true, error: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final locations = await repo.getLocations();
      final readingsFuture = _fetchReadings(locations);
      final weatherFuture = repo.getWeather(lat: 9.03, lng: 38.74);
      final readings = await readingsFuture;
      final weather = await weatherFuture;
      state = state.copyWith(
        isLoading: false,
        locations: locations,
        readings: readings,
        weather: weather ?? state.weather,
        error: null,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _friendly(e));
    }
  }

  Future<Map<String, ReadingModel>> _fetchReadings(
    List<LocationModel> locations,
  ) async {
    final repo = ref.read(airQualityRepositoryProvider);
    final entries = await Future.wait(
      locations
          .where((loc) => loc.deviceId != null && loc.deviceId!.isNotEmpty)
          .map((loc) async {
            try {
              final reading = await repo.getLatestReading(loc.id);
              return reading == null ? null : MapEntry(loc.id, reading);
            } catch (_) {
              return null;
            }
          }),
    );
    return {
      for (final entry in entries.whereType<MapEntry<String, ReadingModel>>())
        entry.key: entry.value,
    };
  }

  /// Refreshes only the live readings and wind indicator used on the map.
  Future<void> refreshReadings() async {
    if (state.locations.isEmpty) return;
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final readingsFuture = _fetchReadings(state.locations);
      final weatherFuture = repo.getWeather(lat: 9.03, lng: 38.74);
      final readings = await readingsFuture;
      final weather = await weatherFuture;
      state = state.copyWith(
        readings: readings,
        weather: weather ?? state.weather,
      );
    } catch (_) {
      // Keep the last known map data if a refresh fails.
    }
  }

  Future<void> searchPlaces(
    String query, {
    bool searchWorldwide = false,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        searchResults: const [],
        searchError: 'Please enter a search query.',
      );
      return;
    }
    state = state.copyWith(isSearching: true, searchError: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final results = await repo.geocode(trimmed, worldwide: searchWorldwide);
      state = state.copyWith(
        isSearching: false,
        searchResults: results,
        searchError: results.isEmpty
            ? 'No places found. Try a different name or tap the map to place a pin.'
            : null,
      );
    } catch (e) {
      state = state.copyWith(
        isSearching: false,
        searchResults: const [],
        searchError: _friendly(e),
      );
    }
  }

  void clearSearchResults() {
    state = state.copyWith(searchResults: const [], searchError: null);
  }

  Future<String?> addLocationPublic({
    required String name,
    required String type,
    required String description,
    required String notes,
    required double lat,
    required double lng,
    required String honeypot,
  }) async {
    if (honeypot.isNotEmpty) return 'Spam detected.';

    if (state.lastSubmissionTime != null) {
      final diff = DateTime.now()
          .difference(state.lastSubmissionTime!)
          .inSeconds;
      if (diff < 10)
        return 'Please wait ${10 - diff} seconds before adding another location.';
    }

    final trimmedName = name.trim();
    if (trimmedName.length < 2 || trimmedName.length > 60) {
      return 'Name must be between 2 and 60 characters.';
    }
    if (description.trim().length > 300)
      return 'Description cannot exceed 300 characters.';
    if (notes.length > 500)
      return 'Surrounding notes cannot exceed 500 characters.';
    if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) {
      return 'Invalid coordinates. Latitude must be between -90 and 90, longitude between -180 and 180.';
    }

    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final newLocation = LocationModel(
        id: 'user-loc-${DateTime.now().millisecondsSinceEpoch}',
        name: trimmedName,
        type: type,
        description: description.trim(),
        notes: notes.trim(),
        lat: lat,
        lng: lng,
        online: false,
      );
      final created = await repo.addLocation(newLocation);
      state = state.copyWith(lastSubmissionTime: DateTime.now());
      await fetchLocations(silent: true);
      // Keep the created id on the returned object via state when available.
      if (created.id.isEmpty) return 'Location was created without an id.';
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<String?> updateLocationDetails(
    LocationModel location, {
    String? deviceId,
  }) async {
    final adminKey = ref.read(adminKeyProvider) ?? '';
    if (adminKey.isEmpty) return 'Enter the admin key first.';
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      await repo.updateLocation(location, adminKey);
      if (deviceId != null) {
        final trimmedDevice = deviceId.trim();
        await repo.linkDevice(
          location.id,
          trimmedDevice.isEmpty ? null : trimmedDevice,
          adminKey,
        );
      }
      await fetchLocations(silent: true);
      await fetchDevices(silent: true);
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  Future<String?> deleteLocation(String locationId) async {
    final adminKey = ref.read(adminKeyProvider) ?? '';
    if (adminKey.isEmpty) return 'Enter the admin key first.';
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      await repo.deleteLocation(locationId, adminKey);
      await fetchLocations(silent: true);
      await fetchDevices(silent: true);
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  /// Verifies the admin key against the API before keeping it in memory.
  Future<String?> authenticateAdmin(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return 'Enter the admin key.';
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final devices = await repo.getDevices(trimmed);
      ref.read(adminKeyProvider.notifier).setKey(trimmed);
      state = state.copyWith(
        devices: devices,
        isLoadingDevices: false,
        devicesError: null,
      );
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }

  void clearAdminKey() {
    ref.read(adminKeyProvider.notifier).setKey(null);
    state = state.copyWith(
      devices: const [],
      isLoadingDevices: false,
      devicesError: null,
    );
  }

  Future<void> fetchDevices({bool silent = false}) async {
    final adminKey = ref.read(adminKeyProvider) ?? '';
    if (adminKey.isEmpty) {
      state = state.copyWith(
        devices: const [],
        isLoadingDevices: false,
        devicesError: null,
      );
      return;
    }
    if (!silent)
      state = state.copyWith(isLoadingDevices: true, devicesError: null);
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final devices = await repo.getDevices(adminKey);
      state = state.copyWith(
        devices: devices,
        isLoadingDevices: false,
        devicesError: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoadingDevices: false,
        devicesError: _friendly(e),
      );
    }
  }

  Future<({DeviceRegistrationResult? result, String? error})> registerDevice({
    required String id,
    String? key,
  }) async {
    final adminKey = ref.read(adminKeyProvider) ?? '';
    if (adminKey.isEmpty) {
      return (result: null, error: 'Enter the admin key first.');
    }
    final trimmedId = id.trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{2,32}$').hasMatch(trimmedId)) {
      return (
        result: null,
        error: 'Device ID must be 2-32 characters: letters, numbers, _ or -',
      );
    }
    final trimmedKey = key?.trim() ?? '';
    if (trimmedKey.isNotEmpty &&
        (trimmedKey.length < 8 || trimmedKey.length > 128)) {
      return (
        result: null,
        error:
            'Device key must be 8-128 characters, or leave it blank to auto-generate one.',
      );
    }
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      final result = await repo.registerDevice(
        id: trimmedId,
        key: trimmedKey.isEmpty ? null : trimmedKey,
        adminKey: adminKey,
      );
      await fetchDevices(silent: true);
      await fetchLocations(silent: true);
      return (result: result, error: null);
    } catch (e) {
      return (result: null, error: _friendly(e));
    }
  }

  Future<String?> deleteDevice(String deviceId) async {
    final adminKey = ref.read(adminKeyProvider) ?? '';
    if (adminKey.isEmpty) return 'Enter the admin key first.';
    try {
      final repo = ref.read(airQualityRepositoryProvider);
      await repo.deleteDevice(deviceId, adminKey);
      await fetchDevices(silent: true);
      await fetchLocations(silent: true);
      return null;
    } catch (e) {
      return _friendly(e);
    }
  }
}

final locationsViewModelProvider =
    StateNotifierProvider<LocationsViewModel, LocationsState>((ref) {
      return LocationsViewModel(ref);
    });
