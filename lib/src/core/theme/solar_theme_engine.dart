import 'dart:math' as math;

/// The two automatic visual modes selected by the
/// [SolarThemeEngine].
///
/// Manual Light/Dark/System selection has been replaced entirely: the active
/// mode is derived from the sun's elevation at the user's latest known
/// coordinates (with a tunnel-blackout override while driving).
enum SolarThemeMode {
  /// Daytime "Alabaster" palette optimised for direct-sunlight readability.
  daylight,

  /// Scotopic-safe "BMW Amber" palette that preserves rhodopsin night vision.
  nightAmber,
}

/// Immutable result of evaluating the solar theme at a point in time.
class SolarThemeState {
  const SolarThemeState({
    required this.mode,
    required this.solarElevationDegrees,
    this.tunnelOverride = false,
  });

  /// The palette that should be active.
  final SolarThemeMode mode;

  /// NOAA solar elevation angle alpha_sun in degrees.
  ///
  /// Positive values are above the horizon; negative values are below it.
  final double solarElevationDegrees;

  /// True when [mode] is night-only because of an active tunnel GPS blackout
  /// while driving above the speed threshold, not because of the sun.
  final bool tunnelOverride;

  /// True while the Night BMW Amber palette is active.
  bool get isNight => mode == SolarThemeMode.nightAmber;

  /// True while the Daylight Alabaster palette is active.
  bool get isDaylight => mode == SolarThemeMode.daylight;

  @override
  bool operator ==(Object other) =>
      other is SolarThemeState &&
      other.mode == mode &&
      other.solarElevationDegrees == solarElevationDegrees &&
      other.tunnelOverride == tunnelOverride;

  @override
  int get hashCode =>
      Object.hash(mode, solarElevationDegrees, tunnelOverride);

  @override
  String toString() =>
      'SolarThemeState(mode: ${mode.name}, elevation: '
      '${solarElevationDegrees.toStringAsFixed(2)} deg, '
      'tunnelOverride: $tunnelOverride)';
}

/// Offline NOAA solar-position calculator and automatic theme selector.
///
/// The calculation is pure Dart and needs no network connection. It uses the
/// NOAA Solar Calculator algorithm (astronomical almanac low-precision solar
/// coordinates) to derive the sun's elevation angle at any date/time and
/// latitude/longitude:
///
/// * [alpha_sun] >= [-daylightThresholdDegrees] (-0.83 deg, the standard
///   sunrise/sunset threshold including refraction and the sun's upper limb)
///   selects [SolarThemeMode.daylight].
/// * [alpha_sun] < -0.83 deg selects [SolarThemeMode.nightAmber].
/// * An active tunnel GPS blackout while driving faster than
///   [tunnelSpeedThresholdKmh] forces [SolarThemeMode.nightAmber] even in
///   daylight, preventing a bright screen from dazzling the driver.
class SolarThemeEngine {
  const SolarThemeEngine._();

  /// Solar elevation threshold for daylight (degrees).
  ///
  /// -0.83 deg is the civil sunrise/sunset definition: the sun's upper limb is
  /// at the horizon accounting for atmospheric refraction.
  static const double daylightThresholdDegrees = -0.83;

  /// Speed above which an active GPS blackout is treated as a tunnel while
  /// driving, forcing the Night BMW Amber palette.
  static const double tunnelSpeedThresholdKmh = 40;

  /// A GPS fix older than this while tracking is considered a blackout.
  static const Duration tunnelFixStaleAfter = Duration(seconds: 8);

  /// Fallback latitude (Cairo) when no location fix is available yet.
  static const double fallbackLatitude = 30.0444;

  /// Fallback longitude (Cairo) when no location fix is available yet.
  static const double fallbackLongitude = 31.2357;

  /// Evaluates the solar theme at [dateTime] for the given coordinates.
  ///
  /// [tunnelBlackout] should be true while the device is in an active GPS
  /// blackout (for example inside a tunnel). It only forces night mode when
  /// [currentSpeedKmh] is greater than [tunnelSpeedThresholdKmh].
  static SolarThemeState evaluate({
    required DateTime dateTime,
    required double latitude,
    required double longitude,
    double currentSpeedKmh = 0,
    bool tunnelBlackout = false,
  }) {
    final double elevation = solarElevationDegrees(
      dateTime: dateTime,
      latitude: latitude,
      longitude: longitude,
    );
    final bool tunnelTrigger =
        tunnelBlackout && currentSpeedKmh > tunnelSpeedThresholdKmh;
    final bool night =
        elevation < daylightThresholdDegrees || tunnelTrigger;
    return SolarThemeState(
      mode: night ? SolarThemeMode.nightAmber : SolarThemeMode.daylight,
      solarElevationDegrees: elevation,
      tunnelOverride: tunnelTrigger && elevation >= daylightThresholdDegrees,
    );
  }

  /// Returns the sun's elevation angle in degrees (negative below horizon).
  ///
  /// Implements the NOAA solar calculator equations. [dateTime] may be in any
  /// timezone; it is converted to UTC internally, and [longitude] is east
  /// positive.
  static double solarElevationDegrees({
    required DateTime dateTime,
    required double latitude,
    required double longitude,
  }) {
    final DateTime utc = dateTime.toUtc();

    // Julian Day from UTC. The Unix epoch 1970-01-01T00:00:00Z is JD
    // 2440587.5.
    final double julianDay =
        utc.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
    // Julian centuries from J2000.0 (2000-01-01T12:00:00Z).
    final double t = (julianDay - 2451545.0) / 36525.0;

    double degToRad(double degrees) => degrees * math.pi / 180.0;
    double radToDeg(double radians) => radians * 180.0 / math.pi;

    // Geometric mean longitude of the sun (deg), referenced to mean equinox.
    double l0 = 280.46646 + t * (36000.76983 + t * 0.0003032);
    l0 = l0 % 360.0;
    if (l0 < 0) l0 += 360.0;

    // Geometric mean anomaly of the sun (deg).
    final double m = 357.52911 + t * (35999.05029 - 0.0001537 * t);

    // Eccentricity of Earth's orbit.
    final double e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);

    // Equation of the centre (deg).
    final double mRad = degToRad(m);
    final double c =
        math.sin(mRad) *
            (1.914602 - t * (0.004817 + 0.000014 * t)) +
        math.sin(2 * mRad) * (0.019993 - 0.000101 * t) +
        math.sin(3 * mRad) * 0.000289;

    // Sun's true longitude and apparent longitude (deg).
    final double trueLongitude = l0 + c;
    final double omega = 125.04 - 1934.136 * t;
    final double apparentLongitude =
        trueLongitude - 0.00569 - 0.00478 * math.sin(degToRad(omega));

    // Mean obliquity of the ecliptic (deg) and corrected obliquity.
    final double meanObliquity = 23.0 +
        (26.0 +
                (21.448 -
                        t *
                            (46.815 +
                                t * (0.00059 - t * 0.001813))) /
                    60.0) /
            60.0;
    final double obliquity =
        meanObliquity + 0.00256 * math.cos(degToRad(omega));

    // Solar declination (rad).
    final double declination = math.asin(
      math.sin(degToRad(obliquity)) *
          math.sin(degToRad(apparentLongitude)),
    );

    // Equation of time (minutes).
    final double y = math.tan(degToRad(obliquity) / 2.0);
    final double y2 = y * y;
    final double l0Rad = degToRad(l0);
    final double equationOfTime =
        4.0 *
        radToDeg(
          y2 * math.sin(2 * l0Rad) -
              2.0 * e * math.sin(mRad) +
              4.0 * e * y * math.sin(mRad) * math.cos(2 * l0Rad) -
              0.5 * y2 * math.sin(4 * l0Rad) -
              1.25 * e * e * math.sin(2 * mRad),
        );

    // True solar time (minutes past midnight).
    final double utcMinutes =
        utc.hour * 60.0 +
        utc.minute +
        utc.second / 60.0 +
        utc.millisecond / 60000.0;
    double trueSolarTime =
        (utcMinutes + equationOfTime + 4.0 * longitude) % 1440.0;
    if (trueSolarTime < 0) trueSolarTime += 1440.0;

    // Hour angle (deg): negative before solar noon, positive after.
    double hourAngle = trueSolarTime / 4.0 - 180.0;
    if (hourAngle < -180.0) hourAngle += 360.0;
    if (hourAngle >= 180.0) hourAngle -= 360.0;

    // Solar zenith angle and elevation (deg).
    final double latRad = degToRad(latitude);
    final double hourAngleRad = degToRad(hourAngle);
    double cosZenith =
        math.sin(latRad) * math.sin(declination) +
        math.cos(latRad) * math.cos(declination) *
            math.cos(hourAngleRad);
    cosZenith = cosZenith.clamp(-1.0, 1.0);
    final double zenith = math.acos(cosZenith);
    return 90.0 - radToDeg(zenith);
  }
}
