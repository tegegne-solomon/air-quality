import 'dart:math' as math;

class IdwSample {
  final double lat;
  final double lng;
  final double value;

  const IdwSample({required this.lat, required this.lng, required this.value});
}

class IdwCell {
  final double lat;
  final double lng;
  final double value;

  const IdwCell({required this.lat, required this.lng, required this.value});
}

class IdwGrid {
  final List<IdwCell> cells;
  final double radiusMeters;

  const IdwGrid({this.cells = const [], this.radiusMeters = 0});

  bool get isEmpty => cells.isEmpty;
}

/// Computes an Inverse Distance Weighting (IDW) grid over the bounding box of
/// [samples]. Returns an empty grid when fewer than three stations report a
/// value, because a surface cannot be interpolated meaningfully from 1–2 points.
IdwGrid computeIdwGrid({
  required List<IdwSample> samples,
  int gridSize = 18,
  double paddingDeg = 0.03,
  double power = 2.0,
}) {
  if (samples.length < 3 || gridSize < 2) return const IdwGrid();

  final minLat = samples.map((s) => s.lat).reduce(math.min) - paddingDeg;
  final maxLat = samples.map((s) => s.lat).reduce(math.max) + paddingDeg;
  final minLng = samples.map((s) => s.lng).reduce(math.min) - paddingDeg;
  final maxLng = samples.map((s) => s.lng).reduce(math.max) + paddingDeg;
  final latSpan = maxLat - minLat;
  final lngSpan = maxLng - minLng;
  if (latSpan <= 0 || lngSpan <= 0) return const IdwGrid();

  final cells = <IdwCell>[];
  for (var row = 0; row < gridSize; row++) {
    final lat = minLat + (row + 0.5) * latSpan / gridSize;
    for (var col = 0; col < gridSize; col++) {
      final lng = minLng + (col + 0.5) * lngSpan / gridSize;
      var weightedSum = 0.0;
      var weightSum = 0.0;
      for (final sample in samples) {
        final dLat = lat - sample.lat;
        final dLng = lng - sample.lng;
        final distance = math.sqrt(dLat * dLat + dLng * dLng);
        if (distance < 1e-9) {
          weightedSum = sample.value;
          weightSum = 1.0;
          break;
        }
        final weight = 1.0 / math.pow(distance, power);
        weightedSum += weight * sample.value;
        weightSum += weight;
      }
      if (weightSum > 0) {
        cells.add(IdwCell(lat: lat, lng: lng, value: weightedSum / weightSum));
      }
    }
  }

  final maxSpan = math.max(latSpan, lngSpan);
  final spacingDeg = maxSpan / gridSize;
  final radiusMeters = math.max(250.0, spacingDeg * 111000 * 0.7);
  return IdwGrid(cells: cells, radiusMeters: radiusMeters);
}
