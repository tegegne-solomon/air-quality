import 'package:flutter_test/flutter_test.dart';

import 'package:air_quality_monitor/core/idw.dart';

void main() {
  final samples = [
    const IdwSample(lat: 9.018, lng: 38.725, value: 400),
    const IdwSample(lat: 8.995, lng: 38.787, value: 250),
    const IdwSample(lat: 8.913, lng: 38.778, value: 900),
    const IdwSample(lat: 8.879, lng: 38.758, value: 120),
  ];

  test('requires at least three samples for an IDW surface', () {
    final grid = computeIdwGrid(samples: samples.take(2).toList());
    expect(grid.isEmpty, true);
    expect(grid.cells, isEmpty);
  });

  test('produces a bounded grid and positive cell radius', () {
    final grid = computeIdwGrid(samples: samples, gridSize: 12);
    expect(grid.cells.length, 12 * 12);
    expect(grid.radiusMeters, greaterThan(0));
    for (final cell in grid.cells) {
      expect(cell.value, inInclusiveRange(120, 900));
    }
  });

  test('returns the exact sample value at a sample location', () {
    final grid = computeIdwGrid(
      samples: const [
        IdwSample(lat: 0, lng: 0, value: 0),
        IdwSample(lat: 4, lng: 4, value: 100),
        IdwSample(lat: 1, lng: 1, value: 10),
      ],
      gridSize: 2,
      paddingDeg: 0,
    );
    final matching = grid.cells.firstWhere(
      (c) => (c.lat - 1).abs() < 1e-9 && (c.lng - 1).abs() < 1e-9,
    );
    expect(matching.value, closeTo(10, 1e-9));
    expect(grid.cells.every((c) => c.value >= 0 && c.value <= 100), true);
  });
}
