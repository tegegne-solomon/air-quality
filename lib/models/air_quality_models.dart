import 'package:intl/intl.dart';

/// Thresholds used by the app when showing air-quality status.
/// Keep in sync with `THRESHOLDS` in backend/src/index.js (raw, uncalibrated sensors).
class AirQualityThresholds {
  static const int gasModerate = 1500;
  static const int gasPoor = 2500;
  static const double dustModerate = 300;
  static const double dustPoor = 1000;

  static AirQualityStatus statusFor({int? gasRaw, double? dustPcs}) {
    var rank = 0;
    if (gasRaw != null) {
      if (gasRaw > gasPoor) {
        rank = 2;
      } else if (gasRaw > gasModerate && rank < 1) {
        rank = 1;
      }
    }
    if (dustPcs != null) {
      if (dustPcs > dustPoor) {
        rank = 2;
      } else if (dustPcs > dustModerate && rank < 1) {
        rank = 1;
      }
    }
    return [
      AirQualityStatus.good,
      AirQualityStatus.moderate,
      AirQualityStatus.poor,
    ][rank];
  }
}

enum AirQualityStatus { good, moderate, poor }

AirQualityStatus parseStatus(String? statusStr) {
  switch (statusStr?.toLowerCase()) {
    case 'good':
      return AirQualityStatus.good;
    case 'moderate':
      return AirQualityStatus.moderate;
    case 'poor':
      return AirQualityStatus.poor;
    default:
      return AirQualityStatus.good;
  }
}

String airQualityStatusToString(AirQualityStatus status) => status.name;

String airQualityStatusLabel(AirQualityStatus status) {
  switch (status) {
    case AirQualityStatus.good:
      return 'Good';
    case AirQualityStatus.moderate:
      return 'Moderate';
    case AirQualityStatus.poor:
      return 'Poor';
  }
}

enum DeviceStatus { normal, warning, alarm, sensorFault }

DeviceStatus parseDeviceStatus(String? value) {
  switch (value?.toUpperCase().trim()) {
    case 'WARNING':
      return DeviceStatus.warning;
    case 'ALARM':
      return DeviceStatus.alarm;
    case 'SENSOR FAULT':
    case 'FAULT':
      return DeviceStatus.sensorFault;
    case 'NORMAL':
    case 'OFFLINE':
    default:
      return DeviceStatus.normal;
  }
}

String deviceStatusLabel(DeviceStatus status) {
  switch (status) {
    case DeviceStatus.normal:
      return 'Normal';
    case DeviceStatus.warning:
      return 'Warning';
    case DeviceStatus.alarm:
      return 'Alarm';
    case DeviceStatus.sensorFault:
      return 'Sensor fault';
  }
}

enum AlertKind { alert, normal, fault }

AlertKind parseAlertKind(String? kindStr) {
  switch (kindStr?.toLowerCase()) {
    case 'a':
      return AlertKind.alert;
    case 'o':
      return AlertKind.normal;
    case 'f':
      return AlertKind.fault;
    default:
      return AlertKind.alert;
  }
}

String alertKindCode(AlertKind kind) {
  switch (kind) {
    case AlertKind.alert:
      return 'a';
    case AlertKind.normal:
      return 'o';
    case AlertKind.fault:
      return 'f';
  }
}

/// Accepts ISO strings, or epoch seconds/milliseconds as number or string.
DateTime? parseApiDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is num) {
    final ms = value.abs() < 100000000000 ? value * 1000 : value;
    return DateTime.fromMillisecondsSinceEpoch(ms.round(), isUtc: true);
  }
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  // Parse numeric strings first: Dart's DateTime.tryParse accepts digits as a
  // (meaningless) far-future year instead of returning null.
  final numeric = num.tryParse(text);
  if (numeric != null) return parseApiDateTime(numeric);
  final parsed = DateTime.tryParse(text);
  return parsed?.toUtc();
}

double? _asDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

int? _asInt(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? _asDouble(value)?.round();
}

// Format UTC DateTime to Africa/Addis_Ababa (UTC+3)
String formatAddisAbabaTime(
  DateTime utcTime, {
  String pattern = 'yyyy-MM-dd HH:mm:ss',
}) {
  final localTime = utcTime.toUtc().add(const Duration(hours: 3));
  return DateFormat(pattern).format(localTime);
}

String formatRelativeTime(DateTime? time) {
  if (time == null) return 'never';
  final diff = DateTime.now().difference(time);
  if (diff.isNegative || diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return '${diff.inDays} d ago';
}

class LocationModel {
  final String id;
  final String name;
  final String type;
  final String description;
  final String notes;
  final double lat;
  final double lng;
  final String? deviceId;
  final bool online;
  final DateTime? lastSeen;

  LocationModel({
    required this.id,
    required this.name,
    this.type = 'Residential',
    this.description = '',
    this.notes = '',
    required this.lat,
    required this.lng,
    this.deviceId,
    required this.online,
    this.lastSeen,
  });

  LocationModel copyWith({
    String? id,
    String? name,
    String? type,
    String? description,
    String? notes,
    double? lat,
    double? lng,
    String? deviceId,
    bool clearDevice = false,
    bool? online,
    DateTime? lastSeen,
  }) {
    return LocationModel(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      description: description ?? this.description,
      notes: notes ?? this.notes,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      deviceId: clearDevice ? null : (deviceId ?? this.deviceId),
      online: online ?? this.online,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }

  factory LocationModel.fromJson(Map<String, dynamic> json) {
    return LocationModel(
      id:
          json['id'] as String? ??
          'loc-${DateTime.now().millisecondsSinceEpoch}',
      name: json['name'] as String? ?? 'Unknown Location',
      type: json['type'] as String? ?? 'Residential',
      description: json['description'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      lat: _asDouble(json['lat']) ?? 9.0,
      lng: _asDouble(json['lng']) ?? 38.7,
      deviceId: (json['device_id'] as String?)?.trim().isEmpty == true
          ? null
          : json['device_id'] as String?,
      online: json['online'] as bool? ?? false,
      lastSeen: parseApiDateTime(json['last_seen']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'description': description,
    'notes': notes,
    'lat': lat,
    'lng': lng,
    'device_id': deviceId,
    'online': online,
    'last_seen': lastSeen?.toUtc().toIso8601String(),
  };
}

class WeatherModel {
  final double windSpeedKmh;

  /// Meteorological wind direction in degrees: the direction the wind blows FROM.
  final double windDirectionDeg;
  final DateTime? time;
  final String source;

  WeatherModel({
    required this.windSpeedKmh,
    required this.windDirectionDeg,
    this.time,
    this.source = 'open-meteo',
  });

  static const List<String> _compassPoints = [
    'N',
    'NE',
    'E',
    'SE',
    'S',
    'SW',
    'W',
    'NW',
  ];

  String get compassLabel {
    final normalized = ((windDirectionDeg % 360) + 360) % 360;
    return _compassPoints[(normalized / 45).round() % 8];
  }

  /// Rotation in radians for an upward-pointing arrow so it points downwind.
  double get downwindArrowRadians =>
      ((windDirectionDeg + 180) % 360) * 3.141592653589793 / 180;

  factory WeatherModel.fromJson(Map<String, dynamic> json) {
    return WeatherModel(
      windSpeedKmh:
          _asDouble(json['wind_speed_kmh'] ?? json['wind_speed']) ?? 0,
      windDirectionDeg:
          _asDouble(json['wind_direction_deg'] ?? json['wind_direction']) ?? 0,
      time: parseApiDateTime(json['time'] ?? json['timestamp']),
      source: json['source'] as String? ?? 'open-meteo',
    );
  }

  Map<String, dynamic> toJson() => {
    'wind_speed_kmh': windSpeedKmh,
    'wind_direction_deg': windDirectionDeg,
    'time': time?.toUtc().toIso8601String(),
    'source': source,
  };
}

class ReadingModel {
  final String locationId;
  final DateTime timestamp;
  final double? temperatureC;
  final double? humidityPct;
  final int? gasRaw;
  final double? dustPcs;
  final AirQualityStatus status;
  final DeviceStatus deviceStatus;

  ReadingModel({
    required this.locationId,
    required this.timestamp,
    this.temperatureC,
    this.humidityPct,
    this.gasRaw,
    this.dustPcs,
    required this.status,
    this.deviceStatus = DeviceStatus.normal,
  });

  factory ReadingModel.fromJson(Map<String, dynamic> json) {
    final gas = _asInt(json['gas_raw'] ?? json['gas']);
    final dust = _asDouble(json['dust_pcs'] ?? json['dust']);
    final parsedStatus = json['status'] as String?;
    return ReadingModel(
      locationId:
          json['location_id'] as String? ??
          json['device_id'] as String? ??
          'unknown',
      timestamp:
          parseApiDateTime(json['timestamp'] ?? json['ts']) ??
          DateTime.now().toUtc(),
      temperatureC: _asDouble(json['temperature_c'] ?? json['temp']),
      humidityPct: _asDouble(json['humidity_pct'] ?? json['hum']),
      gasRaw: gas,
      dustPcs: dust,
      status: parsedStatus == null
          ? AirQualityThresholds.statusFor(gasRaw: gas, dustPcs: dust)
          : parseStatus(parsedStatus),
      deviceStatus: parseDeviceStatus(
        (json['device_status'] ?? json['deviceStatus'] ?? json['alert_status'])
            as String?,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'location_id': locationId,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'temperature_c': temperatureC,
    'humidity_pct': humidityPct,
    'gas_raw': gasRaw,
    'dust_pcs': dustPcs,
    'status': airQualityStatusToString(status),
    'device_status': deviceStatus.name,
  };
}

class AlertModel {
  final DateTime ts;
  final AlertKind kind;
  final String text;
  final String? device;

  AlertModel({
    required this.ts,
    required this.kind,
    required this.text,
    this.device,
  });

  factory AlertModel.fromJson(Map<String, dynamic> json) {
    return AlertModel(
      ts:
          parseApiDateTime(json['ts'] ?? json['timestamp']) ??
          DateTime.now().toUtc(),
      kind: parseAlertKind(json['kind'] as String?),
      text: json['text'] as String? ?? '',
      device: json['device'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'ts': ts.toUtc().toIso8601String(),
    'kind': alertKindCode(kind),
    'text': text,
    if (device != null) 'device': device,
  };
}

class SeriesPointModel {
  final DateTime t;
  final double? temperatureC;
  final double? humidityPct;
  final int? gasRaw;
  final double? dustPcs;

  SeriesPointModel({
    required this.t,
    this.temperatureC,
    this.humidityPct,
    this.gasRaw,
    this.dustPcs,
  });

  factory SeriesPointModel.fromJson(Map<String, dynamic> json) {
    return SeriesPointModel(
      t:
          parseApiDateTime(json['t'] ?? json['timestamp']) ??
          DateTime.now().toUtc(),
      temperatureC: _asDouble(json['temperature_c'] ?? json['temp']),
      humidityPct: _asDouble(json['humidity_pct'] ?? json['hum']),
      gasRaw: _asInt(json['gas_raw'] ?? json['gas']),
      dustPcs: _asDouble(json['dust_pcs'] ?? json['dust']),
    );
  }

  Map<String, dynamic> toJson() => {
    't': t.toUtc().toIso8601String(),
    'temperature_c': temperatureC,
    'humidity_pct': humidityPct,
    'gas_raw': gasRaw,
    'dust_pcs': dustPcs,
  };
}

class MetricSummaryModel {
  final double? min;
  final double? avg;
  final double? max;

  MetricSummaryModel({this.min, this.avg, this.max});

  factory MetricSummaryModel.fromJson(Map<String, dynamic> json) {
    return MetricSummaryModel(
      min: _asDouble(json['min']),
      avg: _asDouble(json['avg']),
      max: _asDouble(json['max']),
    );
  }

  Map<String, dynamic> toJson() => {'min': min, 'avg': avg, 'max': max};
}

class SummaryModel {
  final MetricSummaryModel? temperatureC;
  final MetricSummaryModel? humidityPct;
  final MetricSummaryModel? gasRaw;
  final MetricSummaryModel? dustPcs;
  final double poorSharePct;
  final int sampleCount;

  SummaryModel({
    this.temperatureC,
    this.humidityPct,
    this.gasRaw,
    this.dustPcs,
    required this.poorSharePct,
    required this.sampleCount,
  });

  factory SummaryModel.fromJson(Map<String, dynamic> json) {
    MetricSummaryModel? metric(String key) {
      final raw = json[key];
      return raw is Map
          ? MetricSummaryModel.fromJson(Map<String, dynamic>.from(raw))
          : null;
    }

    return SummaryModel(
      temperatureC: metric('temperature_c'),
      humidityPct: metric('humidity_pct'),
      gasRaw: metric('gas_raw'),
      dustPcs: metric('dust_pcs'),
      poorSharePct: _asDouble(json['poor_share_pct']) ?? 0.0,
      sampleCount: _asInt(json['sample_count']) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'temperature_c': temperatureC?.toJson(),
    'humidity_pct': humidityPct?.toJson(),
    'gas_raw': gasRaw?.toJson(),
    'dust_pcs': dustPcs?.toJson(),
    'poor_share_pct': poorSharePct,
    'sample_count': sampleCount,
  };
}

class LocationSeriesModel {
  final String locationId;
  final String? locationName;
  final String? locationType;
  final List<SeriesPointModel> series;
  final SummaryModel summary;

  LocationSeriesModel({
    required this.locationId,
    this.locationName,
    this.locationType,
    required this.series,
    required this.summary,
  });

  factory LocationSeriesModel.fromJson(Map<String, dynamic> json) {
    final rawSeries = json['series'] as List? ?? const [];
    return LocationSeriesModel(
      locationId: json['location_id'] as String? ?? 'unknown',
      locationName: json['name'] as String?,
      locationType: json['type'] as String?,
      series: rawSeries
          .whereType<Map>()
          .map((e) => SeriesPointModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      summary: json['summary'] is Map
          ? SummaryModel.fromJson(
              Map<String, dynamic>.from(json['summary'] as Map),
            )
          : SummaryModel(poorSharePct: 0, sampleCount: 0),
    );
  }

  Map<String, dynamic> toJson() => {
    'location_id': locationId,
    if (locationName != null) 'name': locationName,
    if (locationType != null) 'type': locationType,
    'series': series.map((e) => e.toJson()).toList(),
    'summary': summary.toJson(),
  };
}

class CompareResponseModel {
  final DateTime from;
  final DateTime to;
  final List<LocationSeriesModel> locations;

  CompareResponseModel({
    required this.from,
    required this.to,
    required this.locations,
  });

  factory CompareResponseModel.fromJson(Map<String, dynamic> json) {
    final rawLocs = json['locations'] as List? ?? const [];
    return CompareResponseModel(
      from:
          parseApiDateTime(json['from']) ??
          DateTime.now().toUtc().subtract(const Duration(days: 1)),
      to: parseApiDateTime(json['to']) ?? DateTime.now().toUtc(),
      locations: rawLocs
          .whereType<Map>()
          .map(
            (e) => LocationSeriesModel.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'from': from.toUtc().toIso8601String(),
    'to': to.toUtc().toIso8601String(),
    'locations': locations.map((e) => e.toJson()).toList(),
  };
}

class FactorModel {
  final String locationId;
  final String text;

  FactorModel({required this.locationId, required this.text});

  factory FactorModel.fromJson(Map<String, dynamic> json) {
    return FactorModel(
      locationId: json['location_id'] as String? ?? '',
      text: json['text'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {'location_id': locationId, 'text': text};
}

class ReportMetricModel {
  final String metric;
  final String text;

  ReportMetricModel({required this.metric, required this.text});

  factory ReportMetricModel.fromJson(Map<String, dynamic> json) {
    return ReportMetricModel(
      metric: json['metric'] as String? ?? '',
      text: json['text'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {'metric': metric, 'text': text};
}

class ReportModel {
  final String overview;
  final List<ReportMetricModel> metrics;
  final List<FactorModel> explanations;
  final String limitations;
  final String conclusion;

  ReportModel({
    required this.overview,
    required this.metrics,
    required this.explanations,
    required this.limitations,
    required this.conclusion,
  });

  factory ReportModel.fromJson(Map<String, dynamic> json) {
    final rawMetrics = json['metrics'] as List? ?? const [];
    final rawExplanations = json['explanations'] as List? ?? const [];
    return ReportModel(
      overview: json['overview'] as String? ?? '',
      metrics: rawMetrics
          .whereType<Map>()
          .map((e) => ReportMetricModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      explanations: rawExplanations
          .whereType<Map>()
          .map((e) => FactorModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      limitations: json['limitations'] as String? ?? '',
      conclusion: json['conclusion'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'overview': overview,
    'metrics': metrics.map((e) => e.toJson()).toList(),
    'explanations': explanations.map((e) => e.toJson()).toList(),
    'limitations': limitations,
    'conclusion': conclusion,
  };
}

class AnalysisModel {
  final ReportModel? report;
  final String summary;
  final List<String> keyPoints;
  final List<FactorModel> likelyFactors;
  final Map<String, dynamic> dataUsed;
  final DateTime generatedAt;
  final String disclaimer;

  AnalysisModel({
    this.report,
    required this.summary,
    required this.keyPoints,
    required this.likelyFactors,
    required this.dataUsed,
    required this.generatedAt,
    required this.disclaimer,
  });

  factory AnalysisModel.fromJson(Map<String, dynamic> json) {
    final rawFactors = json['likely_factors'] as List? ?? const [];
    final rawPoints = json['key_points'] as List? ?? const [];
    ReportModel? report;
    if (json['report'] is Map) {
      report = ReportModel.fromJson(
        Map<String, dynamic>.from(json['report'] as Map),
      );
    }
    return AnalysisModel(
      report: report,
      summary: json['summary'] as String? ?? '',
      keyPoints: rawPoints.map((e) => e.toString()).toList(),
      likelyFactors: rawFactors
          .whereType<Map>()
          .map((e) => FactorModel.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      dataUsed: json['data_used'] is Map
          ? Map<String, dynamic>.from(json['data_used'] as Map)
          : const {},
      generatedAt:
          parseApiDateTime(json['generated_at']) ?? DateTime.now().toUtc(),
      disclaimer:
          json['disclaimer'] as String? ??
          'AI-generated interpretation of the measured data and the location notes. '
              'Contributing factors are possible explanations, not confirmed causes. '
              'Sensor values are relative and uncalibrated.',
    );
  }

  Map<String, dynamic> toJson() => {
    if (report != null) 'report': report!.toJson(),
    'summary': summary,
    'key_points': keyPoints,
    'likely_factors': likelyFactors.map((e) => e.toJson()).toList(),
    'data_used': dataUsed,
    'generated_at': generatedAt.toUtc().toIso8601String(),
    'disclaimer': disclaimer,
  };
}

class GeocodeModel {
  final String displayName;
  final double lat;
  final double lng;

  GeocodeModel({
    required this.displayName,
    required this.lat,
    required this.lng,
  });

  factory GeocodeModel.fromJson(Map<String, dynamic> json) {
    return GeocodeModel(
      displayName: json['display_name'] as String? ?? '',
      lat: _asDouble(json['lat']) ?? 0.0,
      lng: _asDouble(json['lng'] ?? json['lon']) ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'display_name': displayName,
    'lat': lat,
    'lng': lng,
  };
}

class DeviceModel {
  final String id;
  final String? locationId;
  final String? locationName;

  DeviceModel({required this.id, this.locationId, this.locationName});

  factory DeviceModel.fromJson(Map<String, dynamic> json) {
    return DeviceModel(
      id: json['id'] as String? ?? '',
      locationId: json['location_id'] as String?,
      locationName: json['location_name'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'location_id': locationId,
    'location_name': locationName,
  };
}

class DeviceRegistrationResult {
  final String id;
  final String? key;

  DeviceRegistrationResult({required this.id, this.key});

  factory DeviceRegistrationResult.fromJson(Map<String, dynamic> json) {
    return DeviceRegistrationResult(
      id: json['id'] as String? ?? '',
      key: json['key'] as String?,
    );
  }
}
