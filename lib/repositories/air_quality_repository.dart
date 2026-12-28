import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../models/air_quality_models.dart';

abstract class AirQualityRepository {
  Future<List<LocationModel>> getLocations();
  Future<ReadingModel?> getLatestReading(String locationId);
  Future<List<ReadingModel>> getReadings(
    String locationId, {
    DateTime? from,
    DateTime? to,
    int limit = 500,
    int? bucketSeconds,
  });
  Future<List<AlertModel>> getAlerts(String locationId, {int limit = 50});
  Future<WeatherModel?> getWeather({double lat = 9.03, double lng = 38.74});
  Future<CompareResponseModel> compareLocations({
    required List<String> locationIds,
    DateTime? from,
    DateTime? to,
    String? bucket,
  });
  Future<List<GeocodeModel>> geocode(String query, {bool worldwide = false});
  Future<AnalysisModel> getAnalysis({
    required List<String> locationIds,
    required DateTime from,
    required DateTime to,
  });
  Future<LocationModel> addLocation(LocationModel location, {String? adminKey});
  Future<LocationModel> updateLocation(LocationModel location, String adminKey);
  Future<void> deleteLocation(String locationId, String adminKey);

  // Admin device management / location linking.
  Future<void> linkDevice(String locationId, String? deviceId, String adminKey);
  Future<List<DeviceModel>> getDevices(String adminKey);
  Future<DeviceRegistrationResult> registerDevice({
    required String id,
    String? key,
    required String adminKey,
  });
  Future<void> deleteDevice(String deviceId, String adminKey);
}

class ApiAirQualityRepository implements AirQualityRepository {
  final ApiClient apiClient;

  ApiAirQualityRepository({required this.apiClient});

  String _extractError(dynamic error) {
    if (error is DioException) {
      if (error.error is String) return error.error as String;
      if (error.message != null && error.message!.isNotEmpty)
        return error.message!;
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  Options _adminOptions(String adminKey) =>
      Options(headers: {'X-Admin-Key': adminKey});

  @override
  Future<List<LocationModel>> getLocations() async {
    try {
      final response = await apiClient.dio.get('/api/locations');
      final list = response.data as List;
      return list
          .whereType<Map>()
          .map((e) => LocationModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<ReadingModel?> getLatestReading(String locationId) async {
    try {
      final response = await apiClient.dio.get(
        '/api/readings/latest',
        queryParameters: {'location_id': locationId},
      );
      final data = response.data;
      if (data is! Map) return null;
      final reading = data['reading'];
      if (reading is! Map) return null;
      final json = Map<String, dynamic>.from(reading);
      json['location_id'] = locationId;
      json['device_status'] ??= data['device_status'];
      return ReadingModel.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ReadingModel>> getReadings(
    String locationId, {
    DateTime? from,
    DateTime? to,
    int limit = 500,
    int? bucketSeconds,
  }) async {
    final params = <String, dynamic>{'location_id': locationId, 'limit': limit};
    if (from != null) params['from'] = from.toUtc().toIso8601String();
    if (to != null) params['to'] = to.toUtc().toIso8601String();
    if (bucketSeconds != null) params['bucket'] = bucketSeconds;

    try {
      final response = await apiClient.dio.get(
        '/api/readings',
        queryParameters: params,
      );
      final list = response.data as List;
      return list
          .whereType<Map>()
          .map(
            (e) => ReadingModel.fromJson({
              ...Map<String, dynamic>.from(e),
              'location_id': locationId,
            }),
          )
          .toList();
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<WeatherModel?> getWeather({
    double lat = 9.03,
    double lng = 38.74,
  }) async {
    try {
      final response = await apiClient.dio.get(
        '/api/weather',
        queryParameters: {'lat': lat, 'lng': lng},
      );
      final data = response.data;
      if (data is! Map) return null;
      final json = Map<String, dynamic>.from(data);
      if (!json.containsKey('wind_speed_kmh') ||
          !json.containsKey('wind_direction_deg')) {
        return null;
      }
      return WeatherModel.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<AlertModel>> getAlerts(
    String locationId, {
    int limit = 50,
  }) async {
    try {
      final response = await apiClient.dio.get(
        '/api/alerts',
        queryParameters: {'location_id': locationId, 'limit': limit},
      );
      final list = response.data as List;
      return list
          .whereType<Map>()
          .map((e) => AlertModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<CompareResponseModel> compareLocations({
    required List<String> locationIds,
    DateTime? from,
    DateTime? to,
    String? bucket,
  }) async {
    final now = DateTime.now().toUtc();
    final start = (from ?? now.subtract(const Duration(days: 7))).toUtc();
    final end = (to ?? now).toUtc();
    final durationDays = end.difference(start).inDays;
    final resolvedBucket = bucket ?? (durationDays <= 7 ? 'hour' : 'day');

    final params = <String, dynamic>{
      'location_ids': locationIds.join(','),
      'bucket': resolvedBucket,
      'from': start.toIso8601String(),
      'to': end.toIso8601String(),
    };

    try {
      final response = await apiClient.dio.get(
        '/api/compare',
        queryParameters: params,
      );
      return CompareResponseModel.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<List<GeocodeModel>> geocode(
    String query, {
    bool worldwide = false,
  }) async {
    try {
      final response = await apiClient.dio.get(
        '/api/geocode',
        queryParameters: {'q': query, if (worldwide) 'worldwide': '1'},
        options: Options(receiveTimeout: const Duration(seconds: 20)),
      );
      final list = response.data as List;
      return list
          .whereType<Map>()
          .map((e) => GeocodeModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<AnalysisModel> getAnalysis({
    required List<String> locationIds,
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final response = await apiClient.dio.post(
        '/api/analysis',
        data: {
          'location_ids': locationIds,
          'from': from.toUtc().toIso8601String(),
          'to': to.toUtc().toIso8601String(),
        },
        options: Options(receiveTimeout: const Duration(seconds: 40)),
      );
      return AnalysisModel.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<LocationModel> addLocation(
    LocationModel location, {
    String? adminKey,
  }) async {
    try {
      final payload = {
        'name': location.name,
        'type': location.type,
        'description': location.description,
        'notes': location.notes,
        'lat': location.lat,
        'lng': location.lng,
        'website': '', // Honeypot field; must stay empty for real users.
      };
      final response = await apiClient.dio.post(
        '/api/locations',
        data: payload,
      );
      final data = response.data;
      final id = data is Map && data['id'] is String
          ? data['id'] as String
          : location.id;
      return location.copyWith(id: id);
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<LocationModel> updateLocation(
    LocationModel location,
    String adminKey,
  ) async {
    try {
      await apiClient.dio.put(
        '/api/locations/${location.id}',
        data: {
          'name': location.name,
          'type': location.type,
          'description': location.description,
          'notes': location.notes,
          'lat': location.lat,
          'lng': location.lng,
        },
        options: _adminOptions(adminKey),
      );
      return location;
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<void> deleteLocation(String locationId, String adminKey) async {
    try {
      await apiClient.dio.delete(
        '/api/locations/$locationId',
        options: _adminOptions(adminKey),
      );
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<void> linkDevice(
    String locationId,
    String? deviceId,
    String adminKey,
  ) async {
    try {
      await apiClient.dio.put(
        '/api/locations/$locationId/device',
        data: {'device_id': deviceId ?? ''},
        options: _adminOptions(adminKey),
      );
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<List<DeviceModel>> getDevices(String adminKey) async {
    try {
      final response = await apiClient.dio.get(
        '/api/devices',
        options: _adminOptions(adminKey),
      );
      final list = response.data as List;
      return list
          .whereType<Map>()
          .map((e) => DeviceModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<DeviceRegistrationResult> registerDevice({
    required String id,
    String? key,
    required String adminKey,
  }) async {
    try {
      final response = await apiClient.dio.post(
        '/api/devices',
        data: {
          'id': id,
          if (key != null && key.trim().isNotEmpty) 'key': key.trim(),
        },
        options: _adminOptions(adminKey),
      );
      return DeviceRegistrationResult.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }

  @override
  Future<void> deleteDevice(String deviceId, String adminKey) async {
    try {
      await apiClient.dio.delete(
        '/api/devices/$deviceId',
        options: _adminOptions(adminKey),
      );
    } catch (e) {
      throw Exception(_extractError(e));
    }
  }
}

class LocalStorageLocationRepository implements AirQualityRepository {
  static const String _storageKey = 'user_added_locations_v1';
  final MockAirQualityRepository _mockBase = MockAirQualityRepository();

  bool isValidCoordinate(double lat, double lng) {
    return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0;
  }

  bool isWithin50Meters(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusMeters = 6371000.0;
    final dLat = (lat2 - lat1) * (pi / 180.0);
    final dLon = (lon2 - lon1) * (pi / 180.0);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * (pi / 180.0)) *
            cos(lat2 * (pi / 180.0)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusMeters * c <= 50.0;
  }

  Future<List<LocationModel>> _getUserLocations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return [];
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => LocationModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveUserLocations(List<LocationModel> locations) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(locations.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, raw);
  }

  @override
  Future<List<LocationModel>> getLocations() async {
    final seed = await _mockBase.getLocations();
    final user = await _getUserLocations();
    final map = <String, LocationModel>{};
    for (final location in seed) {
      map[location.id] = location;
    }
    for (final location in user) {
      map[location.id] = location;
    }
    return map.values.toList();
  }

  @override
  Future<ReadingModel?> getLatestReading(String locationId) async {
    try {
      return await _mockBase.getLatestReading(locationId);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ReadingModel>> getReadings(
    String locationId, {
    DateTime? from,
    DateTime? to,
    int limit = 500,
    int? bucketSeconds,
  }) async {
    try {
      return await _mockBase.getReadings(
        locationId,
        from: from,
        to: to,
        limit: limit,
        bucketSeconds: bucketSeconds,
      );
    } catch (_) {
      return [];
    }
  }

  @override
  Future<WeatherModel?> getWeather({
    double lat = 9.03,
    double lng = 38.74,
  }) async {
    try {
      return await _mockBase.getWeather(lat: lat, lng: lng);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<AlertModel>> getAlerts(
    String locationId, {
    int limit = 50,
  }) async {
    try {
      return await _mockBase.getAlerts(locationId, limit: limit);
    } catch (_) {
      return [];
    }
  }

  @override
  Future<CompareResponseModel> compareLocations({
    required List<String> locationIds,
    DateTime? from,
    DateTime? to,
    String? bucket,
  }) async {
    return _mockBase.compareLocations(
      locationIds: locationIds,
      from: from,
      to: to,
      bucket: bucket,
    );
  }

  @override
  Future<List<GeocodeModel>> geocode(
    String query, {
    bool worldwide = false,
  }) async {
    return _mockBase.geocode(query, worldwide: worldwide);
  }

  @override
  Future<AnalysisModel> getAnalysis({
    required List<String> locationIds,
    required DateTime from,
    required DateTime to,
  }) async {
    return _mockBase.getAnalysis(locationIds: locationIds, from: from, to: to);
  }

  @override
  Future<LocationModel> addLocation(
    LocationModel location, {
    String? adminKey,
  }) async {
    if (!isValidCoordinate(location.lat, location.lng)) {
      throw Exception('Invalid coordinates.');
    }
    final allLocations = await getLocations();
    for (final existing in allLocations) {
      if (isWithin50Meters(
        existing.lat,
        existing.lng,
        location.lat,
        location.lng,
      )) {
        throw Exception(
          'A location already exists within 50 meters ("${existing.name}").',
        );
      }
    }
    final userLocations = await _getUserLocations();
    userLocations.add(location);
    await _saveUserLocations(userLocations);
    return location;
  }

  @override
  Future<LocationModel> updateLocation(
    LocationModel location,
    String adminKey,
  ) async {
    final userLocations = await _getUserLocations();
    final index = userLocations.indexWhere((l) => l.id == location.id);
    if (index != -1) {
      userLocations[index] = location;
      await _saveUserLocations(userLocations);
      return location;
    }
    if (adminKey.isEmpty) {
      throw Exception('Admin key required to edit seed locations.');
    }
    return _mockBase.updateLocation(location, adminKey);
  }

  @override
  Future<void> deleteLocation(String locationId, String adminKey) async {
    final userLocations = await _getUserLocations();
    final initialLength = userLocations.length;
    userLocations.removeWhere((l) => l.id == locationId);
    if (userLocations.length < initialLength) {
      await _saveUserLocations(userLocations);
      return;
    }
    if (adminKey.isEmpty) {
      throw Exception('Admin key required to delete seed locations.');
    }
    await _mockBase.deleteLocation(locationId, adminKey);
  }

  @override
  Future<void> linkDevice(
    String locationId,
    String? deviceId,
    String adminKey,
  ) async {
    if (adminKey.isEmpty)
      throw Exception('Admin key required to link devices.');
    return _mockBase.linkDevice(locationId, deviceId, adminKey);
  }

  @override
  Future<List<DeviceModel>> getDevices(String adminKey) async {
    if (adminKey.isEmpty)
      throw Exception('Admin key required to list devices.');
    return _mockBase.getDevices(adminKey);
  }

  @override
  Future<DeviceRegistrationResult> registerDevice({
    required String id,
    String? key,
    required String adminKey,
  }) async {
    if (adminKey.isEmpty)
      throw Exception('Admin key required to register devices.');
    return _mockBase.registerDevice(id: id, key: key, adminKey: adminKey);
  }

  @override
  Future<void> deleteDevice(String deviceId, String adminKey) async {
    if (adminKey.isEmpty)
      throw Exception('Admin key required to delete devices.');
    return _mockBase.deleteDevice(deviceId, adminKey);
  }
}

class MockAirQualityRepository implements AirQualityRepository {
  final Random _random = Random(42);

  final List<LocationModel> _locations = [
    LocationModel(
      id: 'merkato',
      name: 'Merkato',
      type: 'Market / commercial',
      description:
          'Bustling open-air market area with high vehicular and pedestrian traffic.',
      notes: 'Heavy diesel traffic and roadside dust.',
      lat: 9.018,
      lng: 38.725,
      deviceId: 'ESP32-MERKATO',
      online: true,
      lastSeen: DateTime.now().subtract(const Duration(seconds: 15)),
    ),
    LocationModel(
      id: 'aastu',
      name: 'AASTU',
      type: 'Campus / institutional',
      description:
          'University campus with open green spaces and lower traffic density.',
      notes: 'Surrounded by trees and gardens; outer baseline reference site.',
      lat: 8.879,
      lng: 38.758,
      deviceId: 'ESP32-AASTU',
      online: true,
      lastSeen: DateTime.now().subtract(const Duration(seconds: 10)),
    ),
    LocationModel(
      id: 'piassa',
      name: 'Piassa',
      type: 'Market / commercial',
      description:
          'Central commercial district with high pedestrian density and narrow street canyons.',
      notes: 'Older vehicle traffic, commercial activity and street canyons.',
      lat: 9.0348,
      lng: 38.7497,
      deviceId: 'ESP32-PIASSA',
      online: true,
      lastSeen: DateTime.now().subtract(const Duration(seconds: 12)),
    ),
    LocationModel(
      id: 'bole',
      name: 'Bole',
      type: 'Roadside / traffic',
      description:
          'Arterial commercial corridor with heavy traffic and rapid construction activity.',
      notes: 'Major transport corridor and construction earthworks.',
      lat: 8.995,
      lng: 38.787,
      deviceId: 'ESP32-BOLE',
      online: true,
      lastSeen: DateTime.now().subtract(const Duration(seconds: 11)),
    ),
    LocationModel(
      id: 'kality',
      name: 'Kality',
      type: 'Industrial',
      description:
          'Akaki-Kality industrial zone with manufacturing, heavy trucks and dust generation.',
      notes:
          'Manufacturing facilities, heavy truck movement and unpaved haul routes.',
      lat: 8.913,
      lng: 38.778,
      deviceId: 'ESP32-KALITY',
      online: true,
      lastSeen: DateTime.now().subtract(const Duration(seconds: 14)),
    ),
  ];

  final List<DeviceModel> _devices = [
    DeviceModel(
      id: 'ESP32-MERKATO',
      locationId: 'merkato',
      locationName: 'Merkato',
    ),
    DeviceModel(id: 'ESP32-AASTU', locationId: 'aastu', locationName: 'AASTU'),
    DeviceModel(
      id: 'ESP32-PIASSA',
      locationId: 'piassa',
      locationName: 'Piassa',
    ),
    DeviceModel(id: 'ESP32-BOLE', locationId: 'bole', locationName: 'Bole'),
    DeviceModel(
      id: 'ESP32-KALITY',
      locationId: 'kality',
      locationName: 'Kality',
    ),
  ];

  AirQualityStatus _getStatusFor(double? dust, int? gas) =>
      AirQualityThresholds.statusFor(gasRaw: gas, dustPcs: dust);

  DeviceStatus _deviceStatusFor(AirQualityStatus status) {
    switch (status) {
      case AirQualityStatus.good:
        return DeviceStatus.normal;
      case AirQualityStatus.moderate:
        return DeviceStatus.warning;
      case AirQualityStatus.poor:
        return DeviceStatus.alarm;
    }
  }

  bool _isKnownLocation(String id) => _locations.any((l) => l.id == id);

  double _tempFor(DateTime time, {double noise = 0}) {
    return 22.0 + sin(time.hour * pi / 12) * 5.0 + noise;
  }

  double _humidityFor(DateTime time, {double noise = 0}) {
    return (50.0 - sin(time.hour * pi / 12) * 15.0 + noise).clamp(15.0, 95.0);
  }

  ({double dust, int gas}) _pollutionFor(
    String locationId,
    DateTime time,
    Random rng,
  ) {
    final isRushHour =
        (time.hour >= 7 && time.hour <= 9) ||
        (time.hour >= 17 && time.hour <= 19);
    final rushMultiplier = isRushHour ? 1.5 : 1.0;
    switch (locationId) {
      case 'merkato':
        return (
          dust: (330.0 + rng.nextDouble() * 260.0) * rushMultiplier,
          gas: ((2100 + rng.nextInt(1100)) * rushMultiplier).round(),
        );
      case 'piassa':
        return (
          dust: (250.0 + rng.nextDouble() * 220.0) * rushMultiplier,
          gas: ((1700 + rng.nextInt(900)) * rushMultiplier).round(),
        );
      case 'bole':
        return (
          dust: (180.0 + rng.nextDouble() * 200.0) * (isRushHour ? 1.35 : 1.0),
          gas: ((1300 + rng.nextInt(800)) * (isRushHour ? 1.35 : 1.0)).round(),
        );
      case 'kality':
        return (
          dust: (500.0 + rng.nextDouble() * 450.0) * (isRushHour ? 1.2 : 1.0),
          gas: ((1700 + rng.nextInt(800)) * (isRushHour ? 1.2 : 1.0)).round(),
        );
      case 'aastu':
      default:
        return (
          dust: (110.0 + rng.nextDouble() * 130.0) * (isRushHour ? 1.2 : 1.0),
          gas: ((850 + rng.nextInt(600)) * (isRushHour ? 1.2 : 1.0)).round(),
        );
    }
  }

  ReadingModel _buildReading(String locationId, DateTime time) {
    final pollution = _pollutionFor(locationId, time, _random);
    final status = _getStatusFor(pollution.dust, pollution.gas);
    return ReadingModel(
      locationId: locationId,
      timestamp: time.toUtc(),
      temperatureC: double.parse(
        _tempFor(time, noise: _random.nextDouble() * 2.0).toStringAsFixed(1),
      ),
      humidityPct: double.parse(
        _humidityFor(
          time,
          noise: _random.nextDouble() * 5.0,
        ).toStringAsFixed(1),
      ),
      gasRaw: pollution.gas,
      dustPcs: double.parse(pollution.dust.toStringAsFixed(1)),
      status: status,
      deviceStatus: _deviceStatusFor(status),
    );
  }

  @override
  Future<List<LocationModel>> getLocations() async {
    await Future.delayed(const Duration(milliseconds: 120));
    return _locations
        .map(
          (location) => location.copyWith(
            online: true,
            lastSeen: DateTime.now().subtract(const Duration(seconds: 10)),
          ),
        )
        .toList();
  }

  @override
  Future<ReadingModel?> getLatestReading(String locationId) async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_isKnownLocation(locationId)) return null;
    return _buildReading(locationId, DateTime.now());
  }

  @override
  Future<List<ReadingModel>> getReadings(
    String locationId, {
    DateTime? from,
    DateTime? to,
    int limit = 500,
    int? bucketSeconds,
  }) async {
    await Future.delayed(const Duration(milliseconds: 140));
    if (!_isKnownLocation(locationId)) return [];
    final endTime = (to ?? DateTime.now()).toUtc();
    final startTime = (from ?? endTime.subtract(const Duration(hours: 24)))
        .toUtc();
    if (!startTime.isBefore(endTime)) return [];

    final totalSeconds = endTime.difference(startTime).inSeconds;
    final stepSeconds = bucketSeconds != null
        ? max(1, bucketSeconds)
        : max(1, (totalSeconds / max(1, limit)).ceil());
    final results = <ReadingModel>[];
    var current = startTime;
    var guard = 0;
    while (!current.isAfter(endTime) &&
        results.length < limit &&
        guard < limit + 5) {
      guard++;
      results.add(_buildReading(locationId, current));
      current = current.add(Duration(seconds: stepSeconds));
    }
    return results;
  }

  @override
  Future<WeatherModel?> getWeather({
    double lat = 9.03,
    double lng = 38.74,
  }) async {
    await Future.delayed(const Duration(milliseconds: 80));
    return WeatherModel(
      windSpeedKmh: 12.0,
      windDirectionDeg: 75,
      time: DateTime.now().toUtc(),
      source: 'mock',
    );
  }

  @override
  Future<List<AlertModel>> getAlerts(
    String locationId, {
    int limit = 50,
  }) async {
    await Future.delayed(const Duration(milliseconds: 120));
    if (!_isKnownLocation(locationId)) return [];
    final now = DateTime.now().toUtc();
    final location = _locations.where((l) => l.id == locationId).firstOrNull;
    final device = location?.deviceId ?? 'ESP32-UNKNOWN';
    final count = locationId == 'merkato' ? 6 : 2;
    final alerts = <AlertModel>[];
    for (var i = 0; i < count && i < limit; i++) {
      final time = now.subtract(Duration(hours: i * 3 + _random.nextInt(2)));
      final kinds = [AlertKind.alert, AlertKind.normal, AlertKind.fault];
      final kind = kinds[i % kinds.length];
      final text = kind == AlertKind.alert
          ? 'Dust particle count high'
          : (kind == AlertKind.normal
                ? 'Air quality returned to normal'
                : 'Sensor fault detected on DSM501A');
      alerts.add(AlertModel(ts: time, kind: kind, text: text, device: device));
    }
    return alerts;
  }

  @override
  Future<CompareResponseModel> compareLocations({
    required List<String> locationIds,
    DateTime? from,
    DateTime? to,
    String? bucket,
  }) async {
    await Future.delayed(const Duration(milliseconds: 160));
    final endTime = (to ?? DateTime.now()).toUtc();
    final startTime = (from ?? endTime.subtract(const Duration(days: 7)))
        .toUtc();
    final durationDays = endTime.difference(startTime).inDays;
    final resolvedBucket = bucket ?? (durationDays <= 7 ? 'hour' : 'day');
    final step = resolvedBucket == 'day'
        ? const Duration(days: 1)
        : const Duration(hours: 1);

    final seriesByLocation = <LocationSeriesModel>[];
    for (final locationId in locationIds) {
      final location = _locations.where((l) => l.id == locationId).firstOrNull;
      final series = <SeriesPointModel>[];
      if (location != null) {
        final readings = <ReadingModel>[];
        var current = startTime;
        var guard = 0;
        while (!current.isAfter(endTime) && guard < 2200) {
          guard++;
          readings.add(_buildReading(locationId, current));
          current = current.add(step);
        }
        for (final reading in readings) {
          series.add(
            SeriesPointModel(
              t: reading.timestamp,
              temperatureC: reading.temperatureC,
              humidityPct: reading.humidityPct,
              gasRaw: reading.gasRaw,
              dustPcs: reading.dustPcs,
            ),
          );
        }
        final summary = _summaryFor(readings, resolvedBucket);
        seriesByLocation.add(
          LocationSeriesModel(
            locationId: locationId,
            locationName: location.name,
            locationType: location.type,
            series: series,
            summary: summary,
          ),
        );
      } else {
        seriesByLocation.add(
          LocationSeriesModel(
            locationId: locationId,
            series: const [],
            summary: SummaryModel(poorSharePct: 0, sampleCount: 0),
          ),
        );
      }
    }

    return CompareResponseModel(
      from: startTime,
      to: endTime,
      locations: seriesByLocation,
    );
  }

  SummaryModel _summaryFor(List<ReadingModel> readings, String bucket) {
    if (readings.isEmpty) {
      return SummaryModel(poorSharePct: 0, sampleCount: 0);
    }
    MetricSummaryModel metricOf(double? Function(ReadingModel) selector) {
      final values = readings.map(selector).whereType<double>().toList();
      if (values.isEmpty) return MetricSummaryModel();
      return MetricSummaryModel(
        min: double.parse(values.reduce(min).toStringAsFixed(2)),
        avg: double.parse(
          (values.reduce((a, b) => a + b) / values.length).toStringAsFixed(2),
        ),
        max: double.parse(values.reduce(max).toStringAsFixed(2)),
      );
    }

    final poorCount = readings
        .where((r) => r.status == AirQualityStatus.poor)
        .length;
    return SummaryModel(
      temperatureC: metricOf((r) => r.temperatureC),
      humidityPct: metricOf((r) => r.humidityPct),
      gasRaw: metricOf((r) => r.gasRaw?.toDouble()),
      dustPcs: metricOf((r) => r.dustPcs),
      poorSharePct: double.parse(
        (100 * poorCount / readings.length).toStringAsFixed(1),
      ),
      sampleCount: readings.length,
    );
  }

  @override
  Future<List<GeocodeModel>> geocode(
    String query, {
    bool worldwide = false,
  }) async {
    await Future.delayed(const Duration(milliseconds: 150));
    return [
      GeocodeModel(
        displayName: '$query, Addis Ababa, Ethiopia',
        lat: 9.02,
        lng: 38.74,
      ),
      GeocodeModel(
        displayName: '$query Central Station, Addis Ababa',
        lat: 9.00,
        lng: 38.76,
      ),
    ];
  }

  @override
  Future<AnalysisModel> getAnalysis({
    required List<String> locationIds,
    required DateTime from,
    required DateTime to,
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));
    final primaryLoc = locationIds.isNotEmpty ? locationIds[0] : 'merkato';
    final secondaryLoc = locationIds.length > 1 ? locationIds[1] : 'aastu';
    final primaryName =
        _locations.where((l) => l.id == primaryLoc).firstOrNull?.name ??
        primaryLoc;
    final secondaryName =
        _locations.where((l) => l.id == secondaryLoc).firstOrNull?.name ??
        secondaryLoc;

    return AnalysisModel(
      report: ReportModel(
        overview:
            'Dust is about 2.4 times higher in ${primaryName.toUpperCase()} than in ${secondaryName.toUpperCase()} over the selected period. Overall conditions show distinct diurnal patterns.',
        metrics: [
          ReportMetricModel(
            metric: 'temperature',
            text:
                'Temperature averaged 25.4 °C at $primaryName and 22.1 °C at $secondaryName, representing a 14.9% variance.',
          ),
          ReportMetricModel(
            metric: 'humidity',
            text:
                'Humidity was 48.0% at $primaryName and 55.2% at $secondaryName.',
          ),
          ReportMetricModel(
            metric: 'gas',
            text:
                'Gas levels averaged 2400 ADC at $primaryName versus 1100 ADC at $secondaryName.',
          ),
          ReportMetricModel(
            metric: 'dust',
            text:
                'Dust particle counts averaged 420 pcs at $primaryName compared to 175 pcs at $secondaryName.',
          ),
        ],
        explanations: locationIds
            .map(
              (id) => FactorModel(
                locationId: id,
                text:
                    'At $id, elevated readings may be related to local traffic density, roadside dust, and surrounding commercial activity.',
              ),
            )
            .toList(),
        limitations:
            'Sensor values are relative and uncalibrated. Sample count: 2880 samples over the selected range.',
        conclusion:
            '$primaryName experiences higher particulate and gas loading during peak hours compared to $secondaryName.',
      ),
      summary: 'Mock report analysis for ${locationIds.join(', ')}.',
      keyPoints: [
        'Particulate matter peaks during rush hours.',
        'Gas sensor readings remain elevated in commercial zones.',
      ],
      likelyFactors: locationIds
          .map(
            (id) => FactorModel(
              locationId: id,
              text: 'At $id, readings may be related to local traffic density.',
            ),
          )
          .toList(),
      dataUsed: {
        'sample_count': {for (final id in locationIds) id: 2880},
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
      },
      generatedAt: DateTime.now().toUtc(),
      disclaimer:
          'AI-generated interpretation of the measured data and the location notes. Contributing factors are possible explanations, not confirmed causes. Sensor values are relative and uncalibrated.',
    );
  }

  @override
  Future<LocationModel> addLocation(
    LocationModel location, {
    String? adminKey,
  }) async {
    await Future.delayed(const Duration(milliseconds: 120));
    _locations.add(location);
    return location;
  }

  @override
  Future<LocationModel> updateLocation(
    LocationModel location,
    String adminKey,
  ) async {
    await Future.delayed(const Duration(milliseconds: 120));
    final index = _locations.indexWhere((l) => l.id == location.id);
    if (index == -1) throw Exception('location not found');
    _locations[index] = location;
    // Keep linked device's location name in sync for the mock admin view.
    if (location.deviceId != null) {
      final deviceIndex = _devices.indexWhere((d) => d.id == location.deviceId);
      if (deviceIndex != -1) {
        _devices[deviceIndex] = DeviceModel(
          id: _devices[deviceIndex].id,
          locationId: location.id,
          locationName: location.name,
        );
      }
    }
    return location;
  }

  @override
  Future<void> deleteLocation(String locationId, String adminKey) async {
    await Future.delayed(const Duration(milliseconds: 120));
    if (!_locations.any((l) => l.id == locationId))
      throw Exception('location not found');
    _locations.removeWhere((l) => l.id == locationId);
    for (var i = 0; i < _devices.length; i++) {
      if (_devices[i].locationId == locationId) {
        _devices[i] = DeviceModel(id: _devices[i].id);
      }
    }
  }

  @override
  Future<void> linkDevice(
    String locationId,
    String? deviceId,
    String adminKey,
  ) async {
    await Future.delayed(const Duration(milliseconds: 80));
    final locationIndex = _locations.indexWhere((l) => l.id == locationId);
    if (locationIndex == -1) throw Exception('location not found');
    if (deviceId != null && !_devices.any((d) => d.id == deviceId)) {
      throw Exception('device not found — register the device first');
    }
    final locationName = _locations[locationIndex].name;

    for (var i = 0; i < _devices.length; i++) {
      if (_devices[i].locationId == locationId) {
        _devices[i] = DeviceModel(id: _devices[i].id);
      }
      if (deviceId != null && _devices[i].id == deviceId) {
        _devices[i] = DeviceModel(
          id: _devices[i].id,
          locationId: locationId,
          locationName: locationName,
        );
      }
    }
    // A device feeds at most one location, so detach it from every other location.
    for (var i = 0; i < _locations.length; i++) {
      if (_locations[i].deviceId == deviceId) {
        _locations[i] = _locations[i].copyWith(clearDevice: true);
      }
    }
    if (locationIndex != -1) {
      _locations[locationIndex] = _locations[locationIndex].copyWith(
        deviceId: deviceId,
        clearDevice: deviceId == null,
      );
    }
  }

  @override
  Future<List<DeviceModel>> getDevices(String adminKey) async {
    await Future.delayed(const Duration(milliseconds: 80));
    return List<DeviceModel>.from(_devices);
  }

  @override
  Future<DeviceRegistrationResult> registerDevice({
    required String id,
    String? key,
    required String adminKey,
  }) async {
    await Future.delayed(const Duration(milliseconds: 80));
    final generatedKey = (key == null || key.trim().isEmpty)
        ? List.generate(24, (_) => _random.nextInt(16).toRadixString(16)).join()
        : null;
    _devices.removeWhere((d) => d.id == id);
    _devices.add(DeviceModel(id: id));
    return DeviceRegistrationResult(id: id, key: generatedKey);
  }

  @override
  Future<void> deleteDevice(String deviceId, String adminKey) async {
    await Future.delayed(const Duration(milliseconds: 80));
    _devices.removeWhere((d) => d.id == deviceId);
    for (var i = 0; i < _locations.length; i++) {
      if (_locations[i].deviceId == deviceId) {
        _locations[i] = _locations[i].copyWith(clearDevice: true);
      }
    }
  }
}
