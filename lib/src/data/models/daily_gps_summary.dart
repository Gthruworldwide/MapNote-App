import '../../services/motion_tuning.dart';
import '../../services/polyline_smoother.dart';
import 'track_point.dart';

/// Aggregated GPS metrics for a single calendar day.
///
/// Stored in Hive as a JSON-compatible map via [toMap]/[fromMap] (the same
/// convention as [Place], so no TypeAdapter is needed).
class DailyGpsSummary {
  const DailyGpsSummary({
    required this.date,
    this.totalKm = 0,
    this.maxSpeedKmh = 0,
    this.lastLatitude,
    this.lastLongitude,
    this.lastFixAt,
    this.path,
    this.trackPoints,
    this.walkKm = 0,
    this.runKm = 0,
    this.vehicleKm = 0,
    this.walkDurationSeconds = 0,
    this.runDurationSeconds = 0,
    this.vehicleDurationSeconds = 0,
    this.stepCount = 0,
  });

  /// The calendar day this summary belongs to, at local midnight.
  final DateTime date;

  /// Total distance travelled that day, in kilometres.
  final double totalKm;

  /// Highest measured speed that day, in km/h.
  final double maxSpeedKmh;

  /// Last accepted fix of the day (null when nothing was recorded). Persisting
  /// it lets a restarted service resume an in-progress trip instead of treating
  /// the next fix as a brand new trip.
  final double? lastLatitude;
  final double? lastLongitude;
  final DateTime? lastFixAt;

  /// The day's recorded route, already jitter-smoothed by `PolylineSmoother`
  /// on the way to disk, or `null` when nothing was recorded.
  ///
  /// An additive key: summaries written before this field existed simply
  /// parse back as `null`. The list may carry thousands of vertices, so it is
  /// deliberately excluded from [==]/[hashCode] — value identity here is the
  /// day's metrics, and deep-comparing whole routes on every equality check
  /// would be a trap.
  final List<RoutePoint>? path;

  /// The day's accepted fixes with their per-fix motion scalars (speed,
  /// accuracy, activity hint), or `null` when nothing was recorded.
  ///
  /// Kept **alongside** [path] rather than replacing it: `path` is the
  /// jitter-smoothed geometry the map draws, while classification needs the
  /// receiver's own speed, which smoothing would invent. Also an additive key
  /// (absent on older records → `null`), and — like [path] — excluded from
  /// [==]/[hashCode] because value identity here is the day's metrics.
  final List<TrackPoint>? trackPoints;

  /// Distance travelled on foot during the day, in kilometres.
  final double walkKm;

  /// Distance travelled running during the day, in kilometres.
  final double runKm;

  /// Distance travelled by vehicle during the day, in kilometres.
  final double vehicleKm;

  /// Time spent walking during the day, in seconds.
  final int walkDurationSeconds;

  /// Time spent running during the day, in seconds.
  final int runDurationSeconds;

  /// Time spent in a vehicle during the day, in seconds.
  final int vehicleDurationSeconds;

  /// Steps the hardware pedometer counted today, summed over the day's walking
  /// and running segments.
  ///
  /// Persisted so the day's totals survive without replaying its track points:
  /// `walkKm` and `runKm` are derived from exactly this count
  /// (`steps × 0.75 m` / `steps × 0.95 m`), so a day recorded before the
  /// pedometer existed reads back as `0` — an honest "not measured", never an
  /// estimate dressed up as a measurement.
  final int stepCount;

  /// Total distance across all modes, in kilometres.
  double get totalModeKm => walkKm + runKm + vehicleKm;

  /// Total time across all modes, in seconds.
  int get totalModeDurationSeconds =>
      walkDurationSeconds + runDurationSeconds + vehicleDurationSeconds;

  DailyGpsSummary copyWith({
    DateTime? date,
    double? totalKm,
    double? maxSpeedKmh,
    double? lastLatitude,
    double? lastLongitude,
    DateTime? lastFixAt,
    List<RoutePoint>? path,
    List<TrackPoint>? trackPoints,
    double? walkKm,
    double? runKm,
    double? vehicleKm,
    int? walkDurationSeconds,
    int? runDurationSeconds,
    int? vehicleDurationSeconds,
    int? stepCount,
  }) {
    return DailyGpsSummary(
      date: date ?? this.date,
      totalKm: totalKm ?? this.totalKm,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      lastLatitude: lastLatitude ?? this.lastLatitude,
      lastLongitude: lastLongitude ?? this.lastLongitude,
      lastFixAt: lastFixAt ?? this.lastFixAt,
      path: path ?? this.path,
      trackPoints: trackPoints ?? this.trackPoints,
      walkKm: walkKm ?? this.walkKm,
      runKm: runKm ?? this.runKm,
      vehicleKm: vehicleKm ?? this.vehicleKm,
      walkDurationSeconds: walkDurationSeconds ?? this.walkDurationSeconds,
      runDurationSeconds: runDurationSeconds ?? this.runDurationSeconds,
      vehicleDurationSeconds:
          vehicleDurationSeconds ?? this.vehicleDurationSeconds,
      stepCount: stepCount ?? this.stepCount,
    );
  }

  /// Stable key for a calendar day: `yyyy-MM-dd`.
  static String dayKey(DateTime day) {
    final String y = day.year.toString().padLeft(4, '0');
    final String m = day.month.toString().padLeft(2, '0');
    final String d = day.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// The local calendar day containing [time], normalised to local midnight.
  ///
  /// The calendar fields are read **after `toLocal()`**, because the two inputs
  /// this is given are not expressed the same way: the trackers call it with
  /// `DateTime.now()` (local) while every fix carries a UTC `timestamp`
  /// (geolocator builds it with `isUtc: true`). Reading the raw fields of a UTC
  /// instant files the fix one day early anywhere east of Greenwich — measured
  /// on device, a 01:09 local walk (22:09 UTC) landed on the previous day, so
  /// "today" stayed empty in Motion history while yesterday grew. Idempotent
  /// for an already-local value, so every existing caller keeps its meaning.
  static DateTime dayOf(DateTime time) {
    final DateTime local = time.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  Map<String, dynamic> toMap() {
    // Local alias: instance fields never promote, and `path` is checked once
    // for both the null guard and the comprehension below.
    final List<RoutePoint>? route = path;
    final List<TrackPoint>? track = trackPoints;
    return <String, dynamic>{
      'date': dayKey(date),
      'total_km': totalKm,
      'max_speed': maxSpeedKmh,
      'last_lat': lastLatitude,
      'last_lon': lastLongitude,
      'last_fix_at': lastFixAt?.toIso8601String(),
      // Stored as [lat, lon, epoch-ms] triples, rounded to 5 decimals
      // (~1.1 m): far finer than the smoothed path's accuracy and roughly
      // half the JSON size of full doubles. `null` (never an empty list)
      // keeps pre-path records byte-identical.
      'path': route == null
          ? null
          : <List<Object?>>[
              for (final RoutePoint point in route)
                <Object?>[
                  _round5(point.latitude),
                  _round5(point.longitude),
                  point.at?.millisecondsSinceEpoch,
                ],
            ],
      // Compact `[lat, lon, epochMs, speed, accuracy, activityCode]` rows. An
      // additive key: summaries written before classification existed simply
      // parse back as `null`, and the classifier then derives speed from the
      // path itself.
      'track_points': track == null
          ? null
          : <List<Object?>>[
              for (final TrackPoint point in track) point.toList(),
            ],
      'walk_km': walkKm,
      'run_km': runKm,
      'vehicle_km': vehicleKm,
      'walk_duration_s': walkDurationSeconds,
      'run_duration_s': runDurationSeconds,
      'vehicle_duration_s': vehicleDurationSeconds,
      'step_count': stepCount,
    };
  }

  /// Restores a stored day.
  ///
  /// [fallbackDate] is supplied by the Hive store from the record's key, so a
  /// malformed or missing `date` field can never silently move a corrupt record
  /// onto today. Every numeric field is range-checked: a wrong-typed value or a
  /// NaN/Infinity glitch degrades to zero (or `null` for optional geometry)
  /// instead of poisoning the whole history and aggregate providers.
  factory DailyGpsSummary.fromMap(
    Map<String, dynamic> map, {
    DateTime? fallbackDate,
  }) {
    final DateTime date =
        _parseDay(map['date']) ?? fallbackDate ?? dayOf(DateTime.now());
    return DailyGpsSummary(
      date: date,
      totalKm:
          _finiteDouble(
            map['total_km'],
            max: MotionTuning.maxDailyDistanceKm,
          ) ??
          0,
      maxSpeedKmh:
          _finiteDouble(map['max_speed'], max: maxPlausibleSpeedKmh) ?? 0,
      lastLatitude: _finiteDouble(
        map['last_lat'],
        min: -90,
        max: 90,
        clamp: false,
      ),
      lastLongitude: _finiteDouble(
        map['last_lon'],
        min: -180,
        max: 180,
        clamp: false,
      ),
      lastFixAt: _parseInstant(map['last_fix_at']),
      path: _parsePath(map['path']),
      trackPoints: _parseTrackPoints(map['track_points']),
      walkKm:
          _finiteDouble(map['walk_km'], max: MotionTuning.maxDailyDistanceKm) ??
          0,
      runKm:
          _finiteDouble(map['run_km'], max: MotionTuning.maxDailyDistanceKm) ??
          0,
      vehicleKm:
          _finiteDouble(
            map['vehicle_km'],
            max: MotionTuning.maxDailyDistanceKm,
          ) ??
          0,
      walkDurationSeconds:
          _finiteInt(
            map['walk_duration_s'],
            max: MotionTuning.maxDailyModeDurationSeconds,
          ) ??
          0,
      runDurationSeconds:
          _finiteInt(
            map['run_duration_s'],
            max: MotionTuning.maxDailyModeDurationSeconds,
          ) ??
          0,
      vehicleDurationSeconds:
          _finiteInt(
            map['vehicle_duration_s'],
            max: MotionTuning.maxDailyModeDurationSeconds,
          ) ??
          0,
      // Additive key: days written before the pedometer (or by a build without
      // a step sensor) parse back as `0` measured steps.
      stepCount: _finiteInt(map['step_count']) ?? 0,
    );
  }

  /// Ceiling for a restored receiver speed (km/h). Faster readings are glitches.
  static const double maxPlausibleSpeedKmh = MotionTuning.maxPlausibleSpeedKmh;

  /// Parses a validated `yyyy-MM-dd` Hive key back into a local calendar day.
  ///
  /// `DateTime` silently normalises an out-of-range day (e.g. Feb 30 → Mar 2),
  /// so the key is round-tripped before it is trusted.
  static DateTime? parseDayKey(String key) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) return null;
    final List<String> parts = key.split('-');
    final int year = int.parse(parts[0]);
    final int month = int.parse(parts[1]);
    final int day = int.parse(parts[2]);
    final DateTime parsed = DateTime(year, month, day);
    return dayKey(parsed) == key ? parsed : null;
  }

  static double? _finiteDouble(
    Object? value, {
    double min = 0,
    double? max,
    bool clamp = true,
  }) {
    if (value is! num || !value.isFinite) return null;
    double result = value.toDouble();
    if (result < min || (max != null && result > max)) {
      if (!clamp) return null;
      if (result < min) result = min;
      if (max != null && result > max) result = max;
    }
    return result.isFinite ? result : null;
  }

  static int? _finiteInt(Object? value, {int min = 0, int? max}) {
    if (value is! num || !value.isFinite) return null;
    int result = value.toInt();
    if (result < min) result = min;
    if (max != null && result > max) result = max;
    return result;
  }

  /// Rounds to 5 decimal places (~1.1 m at the equator).
  static double _round5(double value) => (value * 1e5).roundToDouble() / 1e5;

  /// Tolerant path parser: a missing key, a wrong container type or a single
  /// malformed vertex degrades gracefully (null / fewer points) instead of
  /// failing the whole day's restore.
  static List<RoutePoint>? _parsePath(Object? value) {
    if (value is! List) return null;
    final List<RoutePoint> points = <RoutePoint>[];
    for (final Object? entry in value) {
      if (entry is! List || entry.length < 2) continue;
      final double? lat = _finiteDouble(
        entry[0],
        min: -90,
        max: 90,
        clamp: false,
      );
      final double? lon = _finiteDouble(
        entry[1],
        min: -180,
        max: 180,
        clamp: false,
      );
      if (lat == null || lon == null) continue;
      points.add(
        RoutePoint(
          latitude: lat,
          longitude: lon,
          at: _parseEpoch(entry.length > 2 ? entry[2] : null),
        ),
      );
    }
    return points;
  }

  /// Tolerant track-point parser: same policy as [_parsePath] — a missing or
  /// wrong-typed value yields `null`, and malformed rows are skipped.
  static List<TrackPoint>? _parseTrackPoints(Object? value) {
    if (value is! List) return null;
    final List<TrackPoint> points = <TrackPoint>[];
    for (final Object? entry in value) {
      final TrackPoint? point = TrackPoint.tryFromList(entry);
      if (point != null) points.add(point);
    }
    return points;
  }

  // Epoch bounds keep a corrupt (or hand-edited) timestamp from throwing or
  // placing a fix in a useless year: 2000-01-01 … 2100-01-01 UTC.
  static const int _minEpochMs = 946684800000;
  static const int _maxEpochMs = 4102444800000;

  static DateTime? _parseEpoch(Object? value) {
    if (value is! num || !value.isFinite) return null;
    final int milliseconds = value.toInt();
    if (milliseconds < _minEpochMs || milliseconds > _maxEpochMs) return null;
    try {
      return DateTime.fromMillisecondsSinceEpoch(milliseconds);
    } on RangeError {
      return null;
    }
  }

  static DateTime? _parseInstant(Object? value) {
    if (value is DateTime) {
      return value.year >= 2000 && value.year <= 2100 ? value : null;
    }
    if (value is String) {
      final DateTime? parsed = DateTime.tryParse(value);
      return parsed != null && parsed.year >= 2000 && parsed.year <= 2100
          ? parsed
          : null;
    }
    if (value is int) return _parseEpoch(value);
    return null;
  }

  static DateTime? _parseDay(Object? value) {
    if (value is DateTime) {
      return value.year >= 2000 && value.year <= 2100 ? dayOf(value) : null;
    }
    if (value is String) {
      final DateTime? parsed = DateTime.tryParse(value);
      if (parsed != null && parsed.year >= 2000 && parsed.year <= 2100) {
        return dayOf(parsed);
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is DailyGpsSummary &&
      other.date == date &&
      other.totalKm == totalKm &&
      other.maxSpeedKmh == maxSpeedKmh &&
      other.lastLatitude == lastLatitude &&
      other.lastLongitude == lastLongitude &&
      other.lastFixAt == lastFixAt &&
      other.walkKm == walkKm &&
      other.runKm == runKm &&
      other.vehicleKm == vehicleKm &&
      other.walkDurationSeconds == walkDurationSeconds &&
      other.runDurationSeconds == runDurationSeconds &&
      other.vehicleDurationSeconds == vehicleDurationSeconds &&
      other.stepCount == stepCount;

  @override
  int get hashCode => Object.hash(
    date,
    totalKm,
    maxSpeedKmh,
    lastLatitude,
    lastLongitude,
    lastFixAt,
    walkKm,
    runKm,
    vehicleKm,
    walkDurationSeconds,
    runDurationSeconds,
    vehicleDurationSeconds,
    stepCount,
  );

  @override
  String toString() =>
      'DailyGpsSummary(${dayKey(date)}, ${totalKm.toStringAsFixed(2)} km, '
      '${maxSpeedKmh.toStringAsFixed(1)} km/h)';
}
