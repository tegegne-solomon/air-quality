import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:air_quality_monitor/core/api_client.dart';
import 'package:air_quality_monitor/models/air_quality_models.dart';
import 'package:air_quality_monitor/repositories/air_quality_repository.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object data, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(data),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

({ApiAirQualityRepository repo, _FakeAdapter adapter}) _repoWith(
  ResponseBody Function(RequestOptions options) handler,
) {
  final adapter = _FakeAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://api.test'));
  dio.httpClientAdapter = adapter;
  final client = ApiClient(dioClient: dio);
  return (repo: ApiAirQualityRepository(apiClient: client), adapter: adapter);
}

void main() {
  group('ApiAirQualityRepository contract', () {
    test('getLocations parses the Worker list payload', () async {
      final (:repo, :adapter) = _repoWith(
        (options) => _json([
          {
            'id': 'merkato',
            'name': 'Merkato',
            'type': 'Market / commercial',
            'description': 'Open market',
            'notes': 'Traffic',
            'lat': 9.018,
            'lng': 38.725,
            'device_id': 'ESP32-MERKATO',
            'last_seen': '2026-12-26T12:00:00.000Z',
            'online': true,
          },
        ]),
      );
      final locations = await repo.getLocations();
      expect(adapter.requests.single.path, '/api/locations');
      expect(locations.single.id, 'merkato');
      expect(locations.single.online, true);
      expect(locations.single.lastSeen, DateTime.utc(2026, 12, 26, 12));
    });

    test(
      'getLatestReading merges location_id and top-level device_status',
      () async {
        final (:repo, :adapter) = _repoWith(
          (options) => _json({
            'location_id': 'merkato',
            'online': true,
            'status': 'poor',
            'device_status': 'ALARM',
            'reading': {
              'ts': 1798288289.2,
              'device': 'ESP32-MERKATO',
              'temp': 27,
              'hum': 55,
              'gas': 2600,
              'dust': 1200,
              'timestamp': '2026-12-26T12:31:29.200Z',
              'temperature_c': 27,
              'humidity_pct': 55,
              'gas_raw': 2600,
              'dust_pcs': 1200,
              'status': 'poor',
            },
          }),
        );
        final reading = await repo.getLatestReading('merkato');
        expect(adapter.requests.single.path, '/api/readings/latest');
        expect(
          adapter.requests.single.queryParameters['location_id'],
          'merkato',
        );
        expect(reading, isNotNull);
        expect(reading!.locationId, 'merkato');
        expect(reading.gasRaw, 2600);
        expect(reading.dustPcs, 1200);
        expect(reading.status, AirQualityStatus.poor);
        expect(reading.deviceStatus, DeviceStatus.alarm);
      },
    );

    test(
      'getLatestReading returns null when there is no reading or request fails',
      () async {
        final (repo: repo1, adapter: _) = _repoWith(
          (options) => _json({
            'location_id': 'aastu',
            'online': false,
            'status': 'OFFLINE',
            'reading': null,
          }),
        );
        expect(await repo1.getLatestReading('aastu'), isNull);

        final (repo: repo2, adapter: _) = _repoWith(
          (options) => _json({'detail': 'location not found'}, 404),
        );
        expect(await repo2.getLatestReading('missing'), isNull);
      },
    );

    test('getReadings sends range and limit and parses history', () async {
      final (:repo, :adapter) = _repoWith(
        (options) => _json([
          {
            'ts': 1798288289,
            'device': 'ESP32-MERKATO',
            'temp': 26.5,
            'hum': 57,
            'gas': 1900,
            'dust': 350.5,
            'timestamp': '2026-12-26T12:31:29.000Z',
            'temperature_c': 26.5,
            'humidity_pct': 57,
            'gas_raw': 1900,
            'dust_pcs': 350.5,
            'status': 'moderate',
          },
        ]),
      );
      final from = DateTime.utc(2026, 12, 26, 0);
      final to = DateTime.utc(2026, 12, 26, 12);
      final readings = await repo.getReadings(
        'merkato',
        from: from,
        to: to,
        limit: 250,
      );
      final req = adapter.requests.single;
      expect(req.path, '/api/readings');
      expect(req.queryParameters['location_id'], 'merkato');
      expect(req.queryParameters['limit'], 250);
      expect(req.queryParameters['from'], from.toIso8601String());
      expect(req.queryParameters['to'], to.toIso8601String());
      expect(readings.single.locationId, 'merkato');
      expect(readings.single.gasRaw, 1900);
      expect(readings.single.status, AirQualityStatus.moderate);
    });

    test(
      'getReadings forwards bucketSeconds as a bucket query parameter',
      () async {
        final (:repo, :adapter) = _repoWith((options) => _json([]));
        await repo.getReadings('merkato', limit: 500, bucketSeconds: 900);
        expect(adapter.requests.single.path, '/api/readings');
        expect(adapter.requests.single.queryParameters['bucket'], 900);
      },
    );

    test(
      'getWeather parses wind speed and direction and degrades to null',
      () async {
        final (:repo, :adapter) = _repoWith(
          (options) => _json({
            'lat': 9.03,
            'lng': 38.74,
            'wind_speed_kmh': 12.4,
            'wind_direction_deg': 225,
            'time': '2026-12-27T12:00',
            'source': 'open-meteo',
          }),
        );
        final weather = await repo.getWeather(lat: 9.03, lng: 38.74);
        expect(adapter.requests.single.path, '/api/weather');
        expect(weather, isNotNull);
        expect(weather!.windSpeedKmh, 12.4);
        expect(weather.windDirectionDeg, 225);
        expect(weather.compassLabel, 'SW');
        expect(
          weather.downwindArrowRadians,
          closeTo(45 * 3.141592653589793 / 180, 1e-9),
        );

        final failing = _repoWith(
          (options) => _json({'detail': 'unavailable'}, 502),
        ).repo;
        expect(await failing.getWeather(), isNull);
      },
    );

    test('getAlerts parses ISO timestamps and kinds', () async {
      final (:repo, :adapter) = _repoWith(
        (options) => _json([
          {
            'ts': '2026-12-26T12:31:29.318Z',
            'device': 'ESP32-MERKATO',
            'kind': 'a',
            'text': 'ALERT ESP32-MERKATO: measured gas = 2600, dust = 1200',
          },
        ]),
      );
      final alerts = await repo.getAlerts('merkato', limit: 5);
      expect(adapter.requests.single.path, '/api/alerts');
      expect(adapter.requests.single.queryParameters['limit'], 5);
      expect(alerts.single.kind, AlertKind.alert);
      expect(alerts.single.ts, DateTime.utc(2026, 12, 26, 12, 31, 29, 318));
    });

    test(
      'compareLocations parses series and summary and resolves bucket',
      () async {
        final (:repo, :adapter) = _repoWith(
          (options) => _json({
            'from': '2026-12-07T00:00:00.000Z',
            'to': '2026-12-08T00:00:00.000Z',
            'locations': [
              {
                'location_id': 'merkato',
                'name': 'Merkato',
                'type': 'Market / commercial',
                'series': [
                  {
                    't': '2026-12-07T00:00:00.000Z',
                    'temperature_c': 23.5,
                    'humidity_pct': 55.0,
                    'gas_raw': 1800,
                    'dust_pcs': 420.5,
                  },
                ],
                'summary': {
                  'sample_count': 24,
                  'poor_share_pct': 12.5,
                  'temperature_c': {'min': 20.0, 'avg': 23.0, 'max': 26.0},
                  'humidity_pct': {'min': 45.0, 'avg': 52.0, 'max': 60.0},
                  'gas_raw': {'min': 900, 'avg': 1600, 'max': 2600},
                  'dust_pcs': {'min': 200, 'avg': 500.0, 'max': 1100.0},
                },
              },
            ],
          }),
        );
        final data = await repo.compareLocations(
          locationIds: ['merkato', 'aastu'],
          from: DateTime.utc(2026, 12, 7),
          to: DateTime.utc(2026, 12, 8),
          bucket: 'day',
        );
        final req = adapter.requests.single;
        expect(req.path, '/api/compare');
        expect(req.queryParameters['location_ids'], 'merkato,aastu');
        expect(req.queryParameters['bucket'], 'day');
        expect(data.locations.single.series.single.dustPcs, 420.5);
        expect(data.locations.single.summary.poorSharePct, 12.5);
      },
    );

    test('geocode queries the backend proxy and parses results', () async {
      final (:repo, :adapter) = _repoWith(
        (options) => _json([
          {
            'display_name': 'Bole, Addis Ababa, Ethiopia',
            'lat': 8.995,
            'lng': 38.787,
          },
        ]),
      );
      final results = await repo.geocode('Bole', worldwide: true);
      final req = adapter.requests.single;
      expect(req.path, '/api/geocode');
      expect(req.queryParameters['q'], 'Bole');
      expect(req.queryParameters['worldwide'], '1');
      expect(results.single.displayName, 'Bole, Addis Ababa, Ethiopia');
      expect(results.single.lng, 38.787);
    });

    test('getAnalysis posts range and parses the report', () async {
      final (:repo, :adapter) = _repoWith(
        (options) => _json({
          'report': {
            'overview': 'Merkato dust is higher.',
            'metrics': [
              {'metric': 'dust', 'text': 'Merkato averaged 420 pcs.'},
            ],
            'explanations': [
              {'location_id': 'merkato', 'text': 'May be related to traffic.'},
            ],
            'limitations': 'Relative readings.',
            'conclusion': 'Merkato is dustier.',
          },
          'data_used': {
            'sample_count': {'merkato': 120, 'aastu': 110},
            'from': '2026-12-01T00:00:00.000Z',
            'to': '2026-12-08T00:00:00.000Z',
          },
          'generated_at': '2026-12-08T00:00:05.000Z',
          'disclaimer': 'AI-generated interpretation.',
        }),
      );
      final analysis = await repo.getAnalysis(
        locationIds: ['merkato', 'aastu'],
        from: DateTime.utc(2026, 12, 1),
        to: DateTime.utc(2026, 12, 8),
      );
      final req = adapter.requests.single;
      expect(req.path, '/api/analysis');
      expect(req.method, 'POST');
      final body = req.data as Map;
      expect(body['location_ids'], ['merkato', 'aastu']);
      expect(body['from'], '2026-12-01T00:00:00.000Z');
      expect(analysis.report!.conclusion, 'Merkato is dustier.');
      expect(analysis.dataUsed['sample_count'], {'merkato': 120, 'aastu': 110});
    });

    test(
      'error detail from the API surfaces as a clean Exception message',
      () async {
        final (:repo, :adapter) = _repoWith(
          (options) => _json({'detail': 'admin authorization required'}, 401),
        );
        await expectLater(
          repo.getDevices('wrong-key'),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              'Exception: admin authorization required',
            ),
          ),
        );
        expect(adapter.requests.single.headers['X-Admin-Key'], 'wrong-key');
      },
    );
  });

  group('Admin and location mutations', () {
    test(
      'addLocation posts public payload with honeypot and returns created id',
      () async {
        final (:repo, :adapter) = _repoWith(
          (options) => _json({'ok': true, 'id': 'bole-atlas'}, 201),
        );
        final created = await repo.addLocation(
          LocationModel(
            id: 'user-loc-1',
            name: 'Bole Atlas',
            type: 'Residential',
            description: 'Near the mall',
            notes: 'Busy road',
            lat: 8.995,
            lng: 38.787,
            online: false,
          ),
        );
        final req = adapter.requests.single;
        expect(req.path, '/api/locations');
        expect(req.method, 'POST');
        final body = req.data as Map;
        expect(body['name'], 'Bole Atlas');
        expect(body['lat'], 8.995);
        expect(body['website'], '');
        expect(req.headers.containsKey('X-Admin-Key'), false);
        expect(created.id, 'bole-atlas');
      },
    );

    test('updateLocation and deleteLocation send the admin header', () async {
      final (:repo, :adapter) = _repoWith((options) => _json({'ok': true}));
      final loc = LocationModel(
        id: 'merkato',
        name: 'Merkato Market',
        type: 'Market / commercial',
        description: 'Open market',
        notes: 'Traffic',
        lat: 9.018,
        lng: 38.725,
        online: true,
      );
      await repo.updateLocation(loc, 'secret-key');
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.requests.last.path, '/api/locations/merkato');
      expect(adapter.requests.last.headers['X-Admin-Key'], 'secret-key');
      expect((adapter.requests.last.data as Map)['name'], 'Merkato Market');

      await repo.deleteLocation('merkato', 'secret-key');
      expect(adapter.requests.last.method, 'DELETE');
      expect(adapter.requests.last.path, '/api/locations/merkato');
      expect(adapter.requests.last.headers['X-Admin-Key'], 'secret-key');
    });

    test('linkDevice sends device id or empty string to unlink', () async {
      final (:repo, :adapter) = _repoWith((options) => _json({'ok': true}));
      await repo.linkDevice('aastu', 'ESP32-NEW', 'admin');
      expect(adapter.requests.last.path, '/api/locations/aastu/device');
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.requests.last.data, {'device_id': 'ESP32-NEW'});
      expect(adapter.requests.last.headers['X-Admin-Key'], 'admin');

      await repo.linkDevice('aastu', null, 'admin');
      expect(adapter.requests.last.data, {'device_id': ''});
    });

    test(
      'device registration, listing and deletion use admin endpoints',
      () async {
        final (:repo, :adapter) = _repoWith((options) {
          if (options.method == 'GET') {
            return _json([
              {
                'id': 'ESP32-MERKATO',
                'location_id': 'merkato',
                'location_name': 'Merkato',
              },
            ]);
          }
          if (options.method == 'POST') {
            return _json({
              'ok': true,
              'id': 'ESP32-NEW',
              'key': 'generated-key-123',
            }, 201);
          }
          return _json({'ok': true});
        });

        final devices = await repo.getDevices('admin');
        expect(adapter.requests.last.path, '/api/devices');
        expect(devices.single.locationName, 'Merkato');

        final registered = await repo.registerDevice(
          id: 'ESP32-NEW',
          adminKey: 'admin',
        );
        expect(adapter.requests.last.method, 'POST');
        expect(adapter.requests.last.data, {'id': 'ESP32-NEW'});
        expect(registered.key, 'generated-key-123');

        await repo.registerDevice(
          id: 'ESP32-KEY',
          key: 'my-secret-key',
          adminKey: 'admin',
        );
        expect(adapter.requests.last.data, {
          'id': 'ESP32-KEY',
          'key': 'my-secret-key',
        });

        await repo.deleteDevice('ESP32-NEW', 'admin');
        expect(adapter.requests.last.method, 'DELETE');
        expect(adapter.requests.last.path, '/api/devices/ESP32-NEW');
        expect(adapter.requests.last.headers['X-Admin-Key'], 'admin');
      },
    );
  });
}
