import 'package:flutter_test/flutter_test.dart';

import 'package:air_quality_monitor/models/air_quality_models.dart';

void main() {
  group('AirQualityThresholds', () {
    test('classifies gas and dust boundaries consistently with the Worker', () {
      expect(
        AirQualityThresholds.statusFor(gasRaw: 800, dustPcs: 120),
        AirQualityStatus.good,
      );
      expect(
        AirQualityThresholds.statusFor(gasRaw: 1500, dustPcs: 300),
        AirQualityStatus.good,
      );
      expect(
        AirQualityThresholds.statusFor(gasRaw: 1501, dustPcs: 300),
        AirQualityStatus.moderate,
      );
      expect(
        AirQualityThresholds.statusFor(gasRaw: 1500, dustPcs: 301),
        AirQualityStatus.moderate,
      );
      expect(
        AirQualityThresholds.statusFor(gasRaw: 2501, dustPcs: 100),
        AirQualityStatus.poor,
      );
      expect(
        AirQualityThresholds.statusFor(gasRaw: 100, dustPcs: 1001),
        AirQualityStatus.poor,
      );
      expect(AirQualityThresholds.statusFor(), AirQualityStatus.good);
    });
  });

  group('parseApiDateTime', () {
    test('accepts ISO strings, epoch seconds and milliseconds', () {
      final iso = parseApiDateTime('2026-12-16T12:00:00.000Z');
      expect(iso, isNotNull);
      expect(iso!.isUtc, true);
      expect(iso.year, 2026);
      expect(iso.hour, 12);

      expect(
        parseApiDateTime(1798288289)!.millisecondsSinceEpoch,
        1798288289000,
      );
      expect(
        parseApiDateTime(1798288289000)!.millisecondsSinceEpoch,
        1798288289000,
      );
      expect(
        parseApiDateTime('1798288289')!.millisecondsSinceEpoch,
        1798288289000,
      );
      expect(parseApiDateTime(null), isNull);
      expect(parseApiDateTime('not-a-date'), isNull);
    });

    test('formatAddisAbabaTime converts UTC to UTC+3', () {
      final utc = DateTime.utc(2026, 12, 16, 10, 30);
      expect(formatAddisAbabaTime(utc), '2026-12-16 13:30:00');
    });
  });

  group('LocationModel', () {
    test(
      'fromJson maps API fields, trims blank device ids and parses timestamps',
      () {
        final loc = LocationModel.fromJson({
          'id': 'merkato',
          'name': 'Merkato',
          'type': 'Market / commercial',
          'description': 'Open air market',
          'notes': 'Heavy traffic',
          'lat': 9.018,
          'lng': 38.725,
          'device_id': 'ESP32-MERKATO',
          'online': true,
          'last_seen': '2026-12-13T10:00:00.000Z',
        });
        expect(loc.id, 'merkato');
        expect(loc.type, 'Market / commercial');
        expect(loc.notes, 'Heavy traffic');
        expect(loc.deviceId, 'ESP32-MERKATO');
        expect(loc.online, true);
        expect(loc.lastSeen, DateTime.utc(2026, 12, 13, 10));

        final json = loc.toJson();
        expect(json['type'], 'Market / commercial');
        expect(json['last_seen'], '2026-12-13T10:00:00.000Z');
        expect(json.containsKey('device_id'), true);

        final unlinked = LocationModel.fromJson({
          'id': 'x',
          'name': 'X',
          'lat': '9.0',
          'lng': '38.7',
          'device_id': '   ',
        });
        expect(unlinked.deviceId, isNull);
        expect(unlinked.lat, 9.0);
        expect(unlinked.lng, 38.7);
        expect(unlinked.online, false);
      },
    );

    test('copyWith can clear a linked device', () {
      final linked = LocationModel(
        id: 'a',
        name: 'A',
        lat: 9,
        lng: 38,
        online: true,
        deviceId: 'ESP32-A',
      );
      expect(linked.copyWith(name: 'B').deviceId, 'ESP32-A');
      expect(linked.copyWith(clearDevice: true).deviceId, isNull);
      expect(linked.copyWith(deviceId: 'ESP32-C').deviceId, 'ESP32-C');
    });
  });

  group('ReadingModel', () {
    test(
      'parses latest reading payload with device_status and descriptive aliases',
      () {
        final reading = ReadingModel.fromJson({
          'location_id': 'merkato',
          'ts': 1798288289.235,
          'timestamp': '2026-12-26T12:31:29.235Z',
          'temp': 27,
          'hum': 55,
          'gas': 2600,
          'dust': 1200,
          'dust_low': 2,
          'temperature_c': 27,
          'humidity_pct': 55,
          'gas_raw': 2600,
          'dust_pcs': 1200,
          'status': 'poor',
          'device_status': 'ALARM',
        });
        expect(reading.locationId, 'merkato');
        expect(reading.temperatureC, 27);
        expect(reading.humidityPct, 55);
        expect(reading.gasRaw, 2600);
        expect(reading.dustPcs, 1200);
        expect(reading.status, AirQualityStatus.poor);
        expect(reading.deviceStatus, DeviceStatus.alarm);
        expect(
          reading.timestamp.toUtc(),
          DateTime.utc(2026, 12, 26, 12, 31, 29, 235),
        );
      },
    );

    test('parses null metrics safely and derives status when missing', () {
      final reading = ReadingModel.fromJson({
        'location_id': 'loc-01',
        'timestamp': '2026-12-16T12:00:00Z',
        'temperature_c': null,
        'humidity_pct': 50.0,
        'gas_raw': null,
        'dust_pcs': null,
      });
      expect(reading.locationId, 'loc-01');
      expect(reading.temperatureC, isNull);
      expect(reading.humidityPct, 50.0);
      expect(reading.gasRaw, isNull);
      expect(reading.dustPcs, isNull);
      expect(reading.status, AirQualityStatus.good);
      expect(reading.deviceStatus, DeviceStatus.normal);
    });

    test('parses historical aliases from the Worker history endpoint', () {
      final reading = ReadingModel.fromJson({
        'location_id': 'aastu',
        'ts': 1798288289,
        'temp': 22.5,
        'hum': 61,
        'gas': 900,
        'dust': 140,
        'status': 'good',
      });
      expect(reading.temperatureC, 22.5);
      expect(reading.humidityPct, 61);
      expect(reading.gasRaw, 900);
      expect(reading.dustPcs, 140);
      expect(
        reading.timestamp,
        DateTime.fromMillisecondsSinceEpoch(1798288289000, isUtc: true),
      );
    });
  });

  group('Device status and alert parsing', () {
    test('parseDeviceStatus handles Worker states', () {
      expect(parseDeviceStatus('NORMAL'), DeviceStatus.normal);
      expect(parseDeviceStatus('WARNING'), DeviceStatus.warning);
      expect(parseDeviceStatus('ALARM'), DeviceStatus.alarm);
      expect(parseDeviceStatus('SENSOR FAULT'), DeviceStatus.sensorFault);
      expect(parseDeviceStatus('OFFLINE'), DeviceStatus.normal);
      expect(parseDeviceStatus(null), DeviceStatus.normal);
    });

    test('AlertModel parses alert kinds a, o, f', () {
      AlertModel parse(String kind) => AlertModel.fromJson({
        'ts': '2026-12-16T12:00:00Z',
        'kind': kind,
        'text': 'Event',
        'device': 'ESP32-MERKATO',
      });
      expect(parse('a').kind, AlertKind.alert);
      expect(parse('o').kind, AlertKind.normal);
      expect(parse('f').kind, AlertKind.fault);
      expect(parse('a').device, 'ESP32-MERKATO');
    });

    test('AlertModel accepts ISO strings and numeric epoch timestamps', () {
      final iso = AlertModel.fromJson({
        'ts': '2026-12-16T12:00:00.000Z',
        'kind': 'a',
        'text': 'Dust high',
      });
      expect(iso.ts.toUtc(), DateTime.utc(2026, 12, 16, 12));

      final epochSeconds = AlertModel.fromJson({
        'ts': 1798288289,
        'kind': 'a',
        'text': 'Dust high',
      });
      expect(epochSeconds.ts.millisecondsSinceEpoch, 1798288289000);

      final epochMs = AlertModel.fromJson({
        'ts': 1798288289000,
        'kind': 'o',
        'text': 'Normal',
      });
      expect(epochMs.ts.millisecondsSinceEpoch, 1798288289000);
      expect(epochMs.toJson()['ts'], '2026-12-26T12:31:29.000Z');
    });
  });

  group('Analysis and comparison models', () {
    test('AnalysisModel parses the Worker report shape', () {
      final analysis = AnalysisModel.fromJson({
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
      });
      expect(analysis.report, isNotNull);
      expect(analysis.report!.overview, 'Merkato dust is higher.');
      expect(analysis.report!.metrics.single.metric, 'dust');
      expect(analysis.report!.explanations.single.locationId, 'merkato');
      expect(analysis.report!.limitations, 'Relative readings.');
      expect(analysis.report!.conclusion, 'Merkato is dustier.');
      expect(analysis.generatedAt, DateTime.utc(2026, 12, 8, 0, 0, 5));
      expect(analysis.disclaimer, 'AI-generated interpretation.');
      expect((analysis.dataUsed['sample_count'] as Map)['merkato'], 120);
    });

    test('AnalysisModel falls back to summary shape', () {
      final analysis = AnalysisModel.fromJson({
        'summary': 'Test summary',
        'key_points': ['Point 1'],
        'likely_factors': [
          {'location_id': 'merkato', 'text': 'Traffic factor'},
        ],
        'data_used': {'sample_count': 100},
        'generated_at': '2026-12-13T10:00:00.000Z',
        'disclaimer': 'Test disclaimer',
      });
      expect(analysis.report, isNull);
      expect(analysis.summary, 'Test summary');
      expect(analysis.keyPoints.length, 1);
      expect(analysis.likelyFactors[0].locationId, 'merkato');
    });

    test('CompareResponseModel parses series and summary', () {
      final compare = CompareResponseModel.fromJson({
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
              'poor_share_pct': 33.3,
              'temperature_c': {'min': 20.0, 'avg': 23.0, 'max': 26.0},
              'humidity_pct': {'min': 45.0, 'avg': 52.0, 'max': 60.0},
              'gas_raw': {'min': 900, 'avg': 1600, 'max': 2600},
              'dust_pcs': {'min': 200, 'avg': 500.0, 'max': 1100.0},
            },
          },
        ],
      });
      expect(compare.locations.length, 1);
      final loc = compare.locations.single;
      expect(loc.locationName, 'Merkato');
      expect(loc.series.single.gasRaw, 1800);
      expect(loc.summary.sampleCount, 24);
      expect(loc.summary.poorSharePct, 33.3);
      expect(loc.summary.dustPcs!.avg, 500.0);
    });

    test(
      'WeatherModel parses wind fields, compass label and downwind rotation',
      () {
        final weather = WeatherModel.fromJson({
          'wind_speed_kmh': 14.6,
          'wind_direction_deg': 0,
          'time': '2026-12-27T12:00:00Z',
          'source': 'open-meteo',
        });
        expect(weather.windSpeedKmh, 14.6);
        expect(weather.compassLabel, 'N');
        expect(weather.downwindArrowRadians, closeTo(3.141592653589793, 1e-9));
        expect(weather.time, DateTime.utc(2026, 12, 27, 12));

        final west = WeatherModel(windSpeedKmh: 5, windDirectionDeg: 270);
        expect(west.compassLabel, 'W');
        expect(west.downwindArrowRadians, closeTo(3.141592653589793 / 2, 1e-9));
      },
    );

    test('DeviceModel and registration result parse', () {
      final device = DeviceModel.fromJson({
        'id': 'ESP32-MERKATO',
        'location_id': 'merkato',
        'location_name': 'Merkato',
      });
      expect(device.id, 'ESP32-MERKATO');
      expect(device.locationId, 'merkato');
      expect(device.locationName, 'Merkato');

      final result = DeviceRegistrationResult.fromJson({
        'ok': true,
        'id': 'ESP32-X',
        'key': 'abc12345',
      });
      expect(result.id, 'ESP32-X');
      expect(result.key, 'abc12345');
    });
  });
}
