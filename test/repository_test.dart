import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:air_quality_monitor/models/air_quality_models.dart';
import 'package:air_quality_monitor/repositories/air_quality_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MockAirQualityRepository', () {
    late MockAirQualityRepository repo;

    setUp(() {
      repo = MockAirQualityRepository();
    });

    test('seeds five linked stations for map and IDW demos', () async {
      final locations = await repo.getLocations();
      expect(locations.length, 5);
      expect(
        locations.any(
          (l) => l.id == 'merkato' && l.deviceId == 'ESP32-MERKATO',
        ),
        true,
      );
      expect(
        locations.any((l) => l.id == 'aastu' && l.deviceId == 'ESP32-AASTU'),
        true,
      );
      expect(
        locations.any((l) => l.id == 'piassa' && l.deviceId == 'ESP32-PIASSA'),
        true,
      );
      expect(
        locations.any((l) => l.id == 'bole' && l.deviceId == 'ESP32-BOLE'),
        true,
      );
      expect(
        locations.any((l) => l.id == 'kality' && l.deviceId == 'ESP32-KALITY'),
        true,
      );
      expect(locations.every((l) => l.online), true);
    });

    test('weather returns wind speed and direction', () async {
      final weather = await repo.getWeather(lat: 9.03, lng: 38.74);
      expect(weather, isNotNull);
      expect(weather!.windSpeedKmh, greaterThanOrEqualTo(0));
      expect(weather.windDirectionDeg, inInclusiveRange(0, 360));
      expect(weather.compassLabel, isNotEmpty);
    });

    test(
      'latest reading returns valid reading for known stations only',
      () async {
        final reading = await repo.getLatestReading('merkato');
        expect(reading, isNotNull);
        expect(reading!.locationId, 'merkato');
        expect(reading.temperatureC, greaterThan(0));
        expect(reading.gasRaw, greaterThan(0));
        expect(reading.timestamp.isUtc, true);

        expect(await repo.getLatestReading('unknown'), isNull);
      },
    );

    test('history respects range, limit and ascending order', () async {
      final now = DateTime.now().toUtc();
      final from = now.subtract(const Duration(hours: 6));
      final readings = await repo.getReadings(
        'merkato',
        from: from,
        to: now,
        limit: 20,
      );
      expect(readings, isNotEmpty);
      expect(readings.length, lessThanOrEqualTo(20));
      for (var i = 1; i < readings.length; i++) {
        expect(
          readings[i].timestamp.isBefore(readings[i - 1].timestamp),
          false,
        );
      }
      expect(readings.first.timestamp.isBefore(from), false);
      expect((await repo.getReadings('missing', from: from, to: now)), isEmpty);
    });

    test('alerts respect the limit and expose kinds', () async {
      final limited = await repo.getAlerts('merkato', limit: 2);
      expect(limited.length, 2);
      expect(limited.first.kind, AlertKind.alert);

      final alerts = await repo.getAlerts('merkato');
      expect(alerts.length, 6);
      expect(alerts.any((a) => a.kind == AlertKind.normal), true);
      expect(alerts.any((a) => a.kind == AlertKind.fault), true);
      expect((await repo.getAlerts('aastu')).length, 2);
    });

    test('compareLocations returns aligned series and summaries', () async {
      final compare = await repo.compareLocations(
        locationIds: ['merkato', 'aastu'],
      );
      expect(compare.locations.length, 2);
      expect(compare.locations[0].series.isNotEmpty, true);
      expect(compare.locations[0].summary.sampleCount, greaterThan(0));
      expect(
        compare.locations[0].summary.dustPcs!.max,
        greaterThan(compare.locations[1].summary.dustPcs!.max!),
      );
      expect(
        compare.locations[0].summary.poorSharePct,
        greaterThanOrEqualTo(0),
      );
      expect(compare.locations[0].summary.poorSharePct, lessThanOrEqualTo(100));
    });

    test('worldwide compare buckets by day', () async {
      final now = DateTime.now().toUtc();
      final compare = await repo.compareLocations(
        locationIds: ['merkato'],
        from: now.subtract(const Duration(days: 10)),
        to: now,
        bucket: 'day',
      );
      final series = compare.locations.single.series;
      expect(series.length, 11);
      expect(
        series.first.t.difference(series.last.t).inHours.abs(),
        greaterThanOrEqualTo(240),
      );
    });

    test('geocode and analysis return usable mock insights', () async {
      final places = await repo.geocode('Bole');
      expect(places, hasLength(2));
      expect(places.first.lat, isNot(0));

      final now = DateTime.now().toUtc();
      final analysis = await repo.getAnalysis(
        locationIds: ['merkato', 'aastu'],
        from: now.subtract(const Duration(days: 7)),
        to: now,
      );
      expect(analysis.report, isNotNull);
      expect(analysis.report!.overview, contains('MERKATO'));
      expect(analysis.report!.metrics.length, 4);
      expect(analysis.report!.explanations.length, 2);
      expect(analysis.dataUsed.containsKey('sample_count'), true);
      expect(analysis.disclaimer, isNotEmpty);
    });

    test('admin device lifecycle updates links consistently', () async {
      await repo.linkDevice('aastu', 'ESP32-MERKATO', 'admin');
      var locations = await repo.getLocations();
      expect(
        locations.firstWhere((l) => l.id == 'aastu').deviceId,
        'ESP32-MERKATO',
      );
      expect(locations.firstWhere((l) => l.id == 'merkato').deviceId, isNull);

      var devices = await repo.getDevices('admin');
      expect(
        devices.firstWhere((d) => d.id == 'ESP32-MERKATO').locationId,
        'aastu',
      );
      expect(
        devices.firstWhere((d) => d.id == 'ESP32-AASTU').locationId,
        isNull,
      );

      final registered = await repo.registerDevice(
        id: 'ESP32-NEW',
        adminKey: 'admin',
      );
      expect(registered.key, isNotNull);
      expect(registered.key!.length, 24);
      expect(
        (await repo.getDevices('admin')).any((d) => d.id == 'ESP32-NEW'),
        true,
      );

      await expectLater(
        repo.linkDevice('merkato', 'ESP32-UNKNOWN', 'admin'),
        throwsException,
      );

      await repo.linkDevice('merkato', 'ESP32-MERKATO', 'admin');
      locations = await repo.getLocations();
      expect(
        locations.firstWhere((l) => l.id == 'merkato').deviceId,
        'ESP32-MERKATO',
      );
      expect(locations.firstWhere((l) => l.id == 'aastu').deviceId, isNull);

      await repo.unlinkDeviceForTest('merkato');
      await repo.deleteDevice('ESP32-MERKATO', 'admin');
      devices = await repo.getDevices('admin');
      expect(devices.any((d) => d.id == 'ESP32-MERKATO'), false);
      expect(
        (await repo.getLocations())
            .firstWhere((l) => l.id == 'merkato')
            .deviceId,
        isNull,
      );
    });
  });

  group('LocalStorageLocationRepository', () {
    late LocalStorageLocationRepository repo;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      repo = LocalStorageLocationRepository();
    });

    test(
      'adds public locations and rejects duplicates or invalid coordinates',
      () async {
        final location = LocationModel(
          id: 'user-loc-1',
          name: 'Bole Atlas',
          type: 'Residential',
          lat: 9.061,
          lng: 38.802,
          online: false,
        );
        await repo.addLocation(location);
        var locations = await repo.getLocations();
        expect(locations.length, 6);
        expect(locations.any((l) => l.id == 'user-loc-1'), true);

        await expectLater(
          repo.addLocation(
            LocationModel(
              id: 'dup',
              name: 'Near Bole Atlas',
              lat: 9.0611,
              lng: 38.8021,
              online: false,
            ),
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('50 meters'),
            ),
          ),
        );
        await expectLater(
          repo.addLocation(
            LocationModel(
              id: 'bad',
              name: 'Bad',
              lat: 100,
              lng: 38,
              online: false,
            ),
          ),
          throwsA(
            isA<Exception>().having(
              (e) => e.toString(),
              'message',
              contains('Invalid coordinates'),
            ),
          ),
        );

        await repo.updateLocation(
          location.copyWith(name: 'Bole Atlas'),
          'admin',
        );
        locations = await repo.getLocations();
        expect(
          locations.firstWhere((l) => l.id == 'user-loc-1').name,
          'Bole Atlas',
        );

        await repo.deleteLocation('user-loc-1', 'admin');
        expect(
          (await repo.getLocations()).any((l) => l.id == 'user-loc-1'),
          false,
        );
      },
    );

    test('requires admin key for seed editing and device management', () async {
      final seed = (await repo.getLocations()).firstWhere(
        (l) => l.id == 'merkato',
      );
      await expectLater(
        repo.updateLocation(seed.copyWith(name: 'Changed'), ''),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        repo.deleteLocation('aastu', ''),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        repo.linkDevice('merkato', 'ESP32-AASTU', ''),
        throwsA(isA<Exception>()),
      );
      await expectLater(repo.getDevices(''), throwsA(isA<Exception>()));

      await repo.updateLocation(seed.copyWith(name: 'Merkato Market'), 'admin');
      expect(
        (await repo.getLocations()).firstWhere((l) => l.id == 'merkato').name,
        'Merkato Market',
      );

      await repo.deleteLocation('aastu', 'admin');
      expect((await repo.getLocations()).any((l) => l.id == 'aastu'), false);
    });
  });
}

extension on MockAirQualityRepository {
  Future<void> unlinkDeviceForTest(String locationId) =>
      linkDevice(locationId, null, 'admin');
}
