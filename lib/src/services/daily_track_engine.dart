import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';

import '../core/utils/geo_distance.dart';
import '../core/motion/stationary_idle_detector.dart';
import '../data/local/daily_track_store.dart';
import '../data/models/daily_gps_summary.dart';
import '../data/models/daily_motion_summary.dart';
import '../data/models/track_point.dart';
import '../data/models/trip_segment.dart';
import 'dead_reckoning_service.dart';
import 'gap_recovery_service.dart';
import 'gps_sample_validator.dart';
import 'location_service.dart';
import 'motion_classifier_service.dart';
import 'motion_profiler.dart';
import 'motion_signal.dart';
import 'motion_tuning.dart';
import 'polyline_smoother.dart';

/// Why the most recent `start()` on a daily tracker could not begin tracking.
///
/// Surfaced to the UI so a refused start is never silent: the daily-GPS tile
/// and the AutoMotion card both tell the user whether GPS is off, permission
/// was denied, permission is permanently blocked, or the platform channel
/// failed.
enum TrackStartFailure {
  /// Tracking is live, or the last start succeeded.
  none,

  /// The OS location service (GPS) is switched off.
  locationServiceDisabled,

  /// The runtime location permission was refused this time.
  permissionDenied,

  /// The runtime location permission is permanently blocked.
  permissionDeniedForever,

  /// The platform location channel raised (plugin unavailable / not ready).
  platformError,
}

/// The measurement core shared by [GpsTrackerService] and [AutoMotionService].
///
/// Owns the Haversine distance accumulation, the accuracy / jitter / speed
/// noise filters, the motion-signal gap bridge, the GPS-outage gap-recovery
/// pass, the local-midnight rollover and the periodic crash-resilience flush.
/// It also records the day's **route** — every accepted fix is appended to an
/// in-memory path (see [dayPath]) that is run through [PolylineSmoother] on
/// the way to trip history and exposed smoothed ([smoothedPath]) for the
/// dashboard's offline mini-map, so raw GPS jitter is never rendered or
/// stored. Optionally it fuses GPS speed into a [MotionBehaviorAnalyzer]
/// ([behavior]) that turns harsh maneuvers into [DrivingEvent]s.
/// The two trackers differ only in their storage box, their settings switch
/// and the way their lifecycle is surfaced, so each wraps one engine with its
/// own [DailyTrackStore] and keeps a fully independent lifecycle.
class DailyTrackEngine {
  DailyTrackEngine({
    required this.store,
    MotionSignal? motion,
    GapRecoveryService? gapRecovery,
    DistanceEstimator? deadReckoning,
    PolylineSmoother? smoother,
    this._behavior,
    this.flushEvery = persistInterval,
    this.maxAccuracyMeters = maxAccuracyMetersDefault,
    this.stationaryDetector,
    this.activityHint,
    this.takeSteps,
    this.stepIncrements,
    this.trackBreakdown = false,
    this.onFix,
  }) : _motion = motion ?? const NoMotionSignal(),
       _gapRecovery = gapRecovery ?? const GapRecoveryService(),
       _deadReckoning = deadReckoning ?? const NoopDistanceEstimator(),
       _smoother = smoother ?? const PolylineSmoother();

  /// Where each day's summary is persisted (one Hive box per tracker).
  final DailyTrackStore store;

  /// Movement evidence for the dead-reckoning gap bridge (see [MotionSignal]);
  /// the no-op default keeps unit tests channel-free.
  final MotionSignal _motion;

  /// The gap-recovery rule: judges whether a skipped A→B crossing is
  /// plausible travel and may rejoin today's total (see [GapRecoveryService]).
  final GapRecoveryService _gapRecovery;

  /// Inertial witness for outage windows the Haversine crossing cannot vouch
  /// for (a refused first-fix-back, or a session that ends mid-outage). The
  /// no-op default keeps unit tests channel-free.
  final DistanceEstimator _deadReckoning;

  /// The polyline smoother every recorded vertex passes through before it is
  /// rendered or persisted (see [smoothedPath]).
  final PolylineSmoother _smoother;

  /// Driving-behavior profiler fed with each fix's GPS speed; `null` when the
  /// caller wired no analyzer (unit tests, the phase-1 GPS tracker).
  final MotionBehaviorAnalyzer? _behavior;

  /// Optional stationary/idle detector fed with each fix's speed.
  final StationaryIdleDetector? stationaryDetector;

  /// Optional motion-state hint stamped onto each recorded [TrackPoint]
  /// (`In_Vehicle` / `Walking` / `Still`). Wired to the shared transport
  /// classifier by `AutoMotionService`; `null` (unit tests, the plain GPS
  /// tracker) records an empty hint and the classifier falls back to speed.
  final String Function()? activityHint;

  /// Optional hardware step counter drain, called exactly once per **accepted**
  /// fix (see `StepCounterService.drain`).
  ///
  /// Returns the steps taken since the previous fix, or `null` when the device
  /// has no pedometer. Draining here — after the accuracy gate — is what keeps
  /// the day's step total exact: a fix the filter rejects keeps its steps
  /// pending, and they are attributed to the next accepted fix instead of
  /// being lost.
  final int? Function()? takeSteps;

  /// Optional live feed of per-step increments from the hardware pedometer
  /// (`StepCounterService.increments`).
  ///
  /// The engine folds every delta straight into today's step total, so walking
  /// **indoors** — where no GPS fix is ever accepted — is still counted. `null`
  /// (unit tests, the plain GPS tracker) keeps step counting fed only by the
  /// per-fix [takeSteps] drain.
  final Stream<int>? stepIncrements;

  /// Whether each persist also recomputes the day's three-category breakdown
  /// (walk / run / vehicle distance and duration) and stores it on the
  /// summary.
  ///
  /// Off by default so the plain GPS tracker's records stay byte-identical to
  /// what it wrote before the breakdown existed; `AutoMotionService` turns it
  /// on because its dashboard, aggregates and export all read those fields.
  final bool trackBreakdown;

  /// Optional hook invoked for every **accepted** fix (after the accuracy
  /// gate) with the raw position and its Doppler speed in m/s. Used by
  /// `AutoMotionService` to feed the reactive Phase-2 telemetry engine.
  final void Function(
    Position position,
    double smoothedSpeedMps,
    double accuracyMeters,
  )?
  onFix;

  /// How often the periodic flush runs. Defaults to [persistInterval]; tests
  /// pass a short value so the cadence can be observed without waiting 10 s.
  final Duration flushEvery;

  /// Fixes that moved less than this many metres are GPS jitter, not travel.
  static const int minStepMeters = MotionTuning.minTrackStepMeters;

  /// Stationary Doppler/step speed below this is treated as GPS noise and must
  /// not accumulate phantom distance or spike max/current speed readouts.
  /// $\vec{a}_{meas}$ can show tiny drift while $\vec{v}_{true}=0$, so we apply a
  /// deadband below sensor noise (1.5 km/h).
  static const double stationarySpeedDeadbandKmh =
      MotionTuning.stationarySpeedDeadbandKmh;

  /// Default ceiling for accepted fix accuracy (metres).
  static const double maxAccuracyMetersDefault = 35;

  /// Fixes worse than this horizontal accuracy (metres) are dropped.
  ///
  /// Configurable per tracker: AutoMotion tightens this to ~20 m to reject
  /// indoor GPS drift that would otherwise inflate max-speed readings.
  final double maxAccuracyMeters;

  /// Fixes further apart than this in time belong to separate trips: the gap
  /// is a parked phone or a killed app, not travel, so the jump between the
  /// two fixes must never be counted as distance.
  static const Duration maxFixGap = Duration(minutes: 30);

  /// A longer outage may still be travel (a tunnel, a long underground
  /// stretch), but it is only bridged up to this limit **and** only when the
  /// motion signal proves the device kept moving through the blackout.
  static const Duration maxBridgedGap = Duration(hours: 2);

  /// Speeds above this (km/h) are GPS glitches, not travel: neither a reported
  /// Doppler speed nor a step that implies such a speed may poison the day's
  /// metrics.
  static const double maxPlausibleSpeedKmh = MotionTuning.maxPlausibleSpeedKmh;

  /// The stricter ceiling for the **gap-recovery** pass lives in
  /// [GapRecoveryService.maxPlausibleSpeedKmh]: the straight line between the
  /// last fix before a GPS outage and the first fix after it is only added
  /// back to today's distance when dividing it by the elapsed time suggests a
  /// plausible drive. A bigger implied speed means the jump is a location
  /// error (or travel that plausibly did *not* happen in the gap), never
  /// recovered distance.

  /// A step is only judged by its implied speed when the fix interval is long
  /// enough for that average to mean anything; below this (sub-second samples)
  /// the receiver's own speed report is the only meaningful guard.
  static const Duration minSpeedSampleWindow =
      MotionTuning.minSpeedSampleWindow;

  /// While tracking, the day's metrics are flushed to disk on this cadence even
  /// when no fix arrives, so a crash or a battery pull loses seconds at most.
  static const Duration persistInterval = Duration(seconds: 10);

  /// The day's recorded path is halved (every other vertex kept) whenever it
  /// reaches this many points, so a long high-cadence day stays bounded in
  /// memory and on disk. At the strictest 1 s vehicle sampling that is a bit
  /// over an hour of fixes before the first decimation — and each halving
  /// doubles the effective sampling interval, so the drawn shape is kept
  /// while the count is capped.
  static const int maxPathPoints = 4096;

  /// The classified track is halved at this many points for the same reason as
  /// [maxPathPoints] but on a tighter budget: classification only needs a
  /// representative fix every few seconds, and each entry costs six numbers on
  /// disk. At 2048 points a day still resolves a 3-minute stopover from a dozen
  /// fixes even after a full day of high-cadence sampling.
  static const int maxTrackPoints = 2048;

  double _dayKm = 0;
  double _dayMaxKmh = 0;
  double _currentKmh = 0;
  DateTime _day = DailyGpsSummary.dayOf(DateTime.now());

  /// Last accepted fix, kept as primitives so it can be persisted and restored
  /// (see `DailyGpsSummary.lastLatitude`).
  double _lastLat = 0;
  double _lastLon = 0;
  DateTime? _lastAt;

  /// Every accepted fix of the current day, in order — the raw recorded track
  /// that [smoothedPath] filters and [_saveDay] persists.
  List<RoutePoint> _dayPath = <RoutePoint>[];

  /// The same fixes carrying their motion scalars (see
  /// `DailyGpsSummary.trackPoints`), bounded by [maxTrackPoints]. It is
  /// self-contained — each entry has its own coordinates and timestamp — so it
  /// is decimated independently of [_dayPath] and the two never have to stay
  /// index-aligned.
  List<TrackPoint> _dayTrackPoints = <TrackPoint>[];

  /// True once this run accepted at least one fix (i.e. there is something
  /// worth writing back).
  bool _dirty = false;

  /// Hardware steps counted for the current day, including ones measured while
  /// no fix was accepted (see [stepIncrements]). Re-seeded from the stored day
  /// on restart and never reset except at a day rollover.
  int _liveSteps = 0;

  /// The live pedometer feed subscription opened by [attach] and cancelled by
  /// [detach], so a stopped tracker can never keep counting steps.
  StreamSubscription<int>? _stepSubscription;

  StreamSubscription<Position>? _subscription;
  bool _tracking = false;

  /// True while the platform has reported the location pipeline down (the OS
  /// provider switched off, or the position stream failed). Cleared by the
  /// first *accepted* fix — the "GPS is back" moment the gap-recovery pass
  /// judges — and by [detach].
  bool _outage = false;

  /// The OS provider-status subscription opened by [attach]; cancelled on
  /// [detach] so a stopped tracker can never arm a recovery window.
  StreamSubscription<ServiceStatus>? _serviceStatusSubscription;

  /// Fires after every accepted fix (and at the midnight rollover) so consumers
  /// repaint today's numbers immediately instead of only on a toggle.
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Backs up the local-midnight reset when no fix happens to cross it.
  Timer? _midnightTimer;

  /// Periodic disk flush while tracking (crash resilience).
  Timer? _persistTimer;

  /// True while the position stream is attached.
  bool get isTracking => _tracking;

  /// Total distance recorded today (past sessions + this run), in km.
  double get totalDistanceKm => _dayKm;

  /// Highest speed recorded today, in km/h.
  double get maxSpeedKmh => _dayMaxKmh;

  /// Speed of the most recent accepted fix, in km/h.
  double get currentSpeedKmh => _currentKmh;

  /// Steps the pedometer counted today, including walking with no GPS fix.
  ///
  /// `0` when no live feed is wired (the plain GPS tracker has no pedometer);
  /// with a feed, this is the authoritative day total [AutoMotionService]
  /// surfaces and [_saveDay] persists.
  int get stepsToday => stepIncrements == null ? 0 : _liveSteps;

  /// Whether [stepsToday] is backed by a hardware feed, so readouts can prefer
  /// it over the last persisted summary without ever dropping to `0` on a
  /// device that simply has no pedometer.
  bool get countsLiveSteps => stepIncrements != null;

  /// Raw accepted fixes recorded for the current day (unmodifiable snapshot;
  /// `[]` until the first fix of the day, or after a rollover).
  List<RoutePoint> get dayPath => List<RoutePoint>.unmodifiable(_dayPath);

  /// Today's recorded fixes with their motion scalars, in order.
  List<TrackPoint> get dayTrackPoints =>
      List<TrackPoint>.unmodifiable(_dayTrackPoints);

  /// Today's recorded route with GPS jitter removed — the exact vertices the
  /// dashboard draws and [_saveDay] stores. Recomputed per read; the Kalman
  /// pass is a few microseconds per vertex, so repaint-frequency calls stay
  /// cheap even at [maxPathPoints].
  List<RoutePoint> get smoothedPath => _smoother.smooth(_dayPath);

  /// Emits after every accepted fix, and after the midnight rollover, so
  /// readouts repaint immediately instead of only when the toggle is flipped.
  Stream<void> get changes => _changes.stream;

  /// Re-seeds today's tallies from the day's persisted summary, so a restart
  /// or app foreground never "loses" the morning's tracking. Safe to call at
  /// any time; requires no platform channels.
  ///
  /// Also performs the lazy midnight reset: counters are zeroed whenever the
  /// calendar day has moved on, even if no fix arrived to trigger a rollover.
  Future<void> resyncFromStore() async {
    final DateTime today = DailyGpsSummary.dayOf(DateTime.now());
    if (today != _day) {
      await _rolloverTo(today);
      return;
    }
    final DailyGpsSummary? stored = store.summaryFor(today);
    _dayKm = stored?.totalKm ?? 0;
    _dayMaxKmh = stored?.maxSpeedKmh ?? 0;
    _restoreLastPoint(stored);
    _reseedSteps(stored);
    // A live in-memory path wins; otherwise the day's stored route resumes so
    // the dashboard never loses the morning's path across a restart.
    if (_dayPath.isEmpty) _dayPath = _pathOf(stored);
    if (_dayTrackPoints.isEmpty) _dayTrackPoints = _trackPointsOf(stored);
  }

  /// Resolves the runtime location permission for [locations].
  ///
  /// Returns the typed reason tracking cannot start (GPS off, permission
  /// denied / permanently denied, or a platform channel error), or
  /// [TrackStartFailure.none] when tracking may proceed. Never throws.
  Future<TrackStartFailure> resolveStartFailure(
    LocationService locations,
  ) async {
    try {
      if (!await locations.isServiceEnabled()) {
        return TrackStartFailure.locationServiceDisabled;
      }
      LocationPermission permission = await locations.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await locations.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return TrackStartFailure.permissionDenied;
      }
      if (permission == LocationPermission.deniedForever) {
        return TrackStartFailure.permissionDeniedForever;
      }
      return TrackStartFailure.none;
    } catch (_) {
      // Platform channel unavailable (tests / unsupported platform).
      return TrackStartFailure.platformError;
    }
  }

  /// Records that the location pipeline has been observed down — the OS
  /// provider was switched off (see the service-status listener in [attach])
  /// or the platform stream failed — so everything skipped in between is
  /// judged by the gap-recovery pass when fixes come back instead of being
  /// written off as a dead silence. Idempotent; cleared by the next accepted
  /// fix and by [detach].
  void noteOutage() => _outage = true;

  /// Attaches [source], joins the OS provider-status feed (when given), the
  /// motion signal and arms the rollover and persistence timers. Callers must
  /// resolve location access beforehand.
  ///
  /// [serviceStatus] is the tracker's "GPS switched off/on" feed: a
  /// [ServiceStatus.disabled] event arms gap recovery (see [noteOutage]) so
  /// the distance skipped while the provider was off is measured — not
  /// silently dropped — when fixes resume.
  Future<void> attach(
    Stream<Position> source, {
    Stream<ServiceStatus>? serviceStatus,
  }) async {
    _subscription = source.listen(recordPosition);
    _tracking = true;
    _listenForSteps();
    _listenForProviderOutages(serviceStatus);
    try {
      await _motion.start();
    } catch (_) {
      // Movement sensing is best-effort: plain fix-to-fix tracking continues.
    }
    _scheduleMidnightRollover();
    _startPersistTimer();
  }

  /// Opens the provider-status listener that arms gap recovery. Failures are
  /// swallowed: without a usable status feed the tracker simply keeps the
  /// conservative plain-fix rules and the motion-signal bridge, and stream
  /// failures still arm the same window through the caller's `onError` hook.
  void _listenForProviderOutages(Stream<ServiceStatus>? serviceStatus) {
    unawaited(_serviceStatusSubscription?.cancel());
    _serviceStatusSubscription = null;
    if (serviceStatus == null) return;
    _serviceStatusSubscription = serviceStatus.listen(
      (ServiceStatus status) {
        if (status == ServiceStatus.disabled) noteOutage();
      },
      onError: (Object _, StackTrace _) {
        // No status feed (tests, or a platform without one): the ordinary
        // bridging rules above remain in force.
      },
    );
  }

  /// Opens the live pedometer feed so steps accrue without an accepted fix.
  ///
  /// A missing feed (plain GPS tracker, unit tests) is a no-op; a feed that
  /// errors (no sensor, permission refused) is ignored and the engine keeps its
  /// per-fix fallback. Called from [attach], before the tracker starts the
  /// hardware counter, so no early delta can be missed.
  void _listenForSteps() {
    unawaited(_cancelStepSubscription());
    final Stream<int>? steps = stepIncrements;
    if (steps == null) return;
    _stepSubscription = steps.listen(
      _onStepIncrement,
      onError: (Object _, StackTrace _) {
        // No sensor / permission refused: the day keeps whatever was measured.
      },
    );
  }

  Future<void> _cancelStepSubscription() async {
    final StreamSubscription<int>? subscription = _stepSubscription;
    _stepSubscription = null;
    await subscription?.cancel();
  }

  /// Folds one measured step delta into today's total, even indoors.
  ///
  /// Marking dirty is what makes the periodic flush write the count while the
  /// position stream is silent, and notifying repaints the dashboard without
  /// waiting for the next fix.
  void _onStepIncrement(int steps) {
    if (steps <= 0) return;
    _liveSteps += steps;
    _dirty = true;
    _notify();
  }

  /// Re-seeds the live step total from [stored] without ever lowering the
  /// in-memory count: a mid-session resync must not lose steps already counted.
  void _reseedSteps(DailyGpsSummary? stored) {
    final int storedSteps = stored?.stepCount ?? 0;
    if (storedSteps > _liveSteps) _liveSteps = storedSteps;
  }

  /// Detaches the stream, releases the motion signal and persists the day.
  ///
  /// Tallies are kept in memory afterwards so readouts do not drop to zero; the
  /// next [attach] re-seeds them from the store.
  Future<void> detach() async {
    final bool hasAnything =
        _tracking || _dirty || _dayKm > 0 || _dayMaxKmh > 0;
    _tracking = false;
    _cancelTimers();
    await _subscription?.cancel();
    _subscription = null;
    await _cancelStepSubscription();
    unawaited(_serviceStatusSubscription?.cancel());
    _serviceStatusSubscription = null;
    // A stopped session's outage window never carries over: the next session
    // may start days later, and its first fix must follow the ordinary rules.
    // Before closing it, the inertial estimator gets one last chance to vouch
    // for the span — no fix will ever come to judge this window, and dead
    // reckoning is the only witness left (a GPS-off drive that never came back
    // would otherwise be written off entirely).
    final DateTime? openOutageFrom = _outage ? _lastAt : null;
    _outage = false;
    if (openOutageFrom != null) {
      _applyInertialOutage(openOutageFrom, DateTime.now());
    }
    await _motion.stop();
    _notify();
    if (!hasAnything) return;
    await _saveDay(_day);
  }

  /// Re-points the live subscription at [source] without touching anything
  /// else — used when the power mode changes and the platform stream has to be
  /// re-opened at a different accuracy (see
  /// `LocationService.backgroundTrackingLocationSettings`). Today's tallies,
  /// the last accepted fix, the outage window and the timers all survive, so a
  /// foreground ↔ background switch mid-trip loses no state.
  Future<void> reopen(Stream<Position> source) async {
    final StreamSubscription<Position>? previous = _subscription;
    _subscription = null;
    if (previous != null) {
      try {
        await previous.cancel();
      } catch (_) {
        // A failing teardown must not block the replacement stream.
      }
    }
    // Detached while the old stream was being cancelled: stay detached rather
    // than resurrecting a subscription nobody will ever stop again.
    if (!_tracking) return;
    _subscription = source.listen(recordPosition);
  }

  /// Writes today's metrics to disk right now — no-op when nothing was
  /// recorded since the last write — so a battery-optimisation kill immediately
  /// after the app is backgrounded cannot drop an accepted position.
  Future<void> flush() async {
    if (!_dirty) return;
    await _persistSafely();
  }

  /// Consumes one fix: filters noise, rolls over at midnight, and accumulates
  /// distance into the current day.
  ///
  /// Each accepted fix is written to local storage straight away (best effort)
  /// and announced on [changes], so a crash loses at most one fix and the UI
  /// never shows stale numbers. While tracking, a periodic flush also runs
  /// (see [persistInterval]) so a long outage cannot stall persistence.
  void recordPosition(Position position) {
    // Strict GPS sample integrity — reject NaN, backwards timestamps, and
    /// impossible jumps before any other processing. This protects both the
    /// daily-GPS tracker and AutoMotion from corrupt fixes that would otherwise
    /// pollute distance totals, speed records, and the motion analyzer.
    final GpsSampleValidator validator = const GpsSampleValidator();
    final GpsSampleRejection rejection = validator.validate(
      latitude: position.latitude,
      longitude: position.longitude,
      timestamp: position.timestamp,
      accuracyMeters: position.accuracy,
      speedMetersPerSecond: position.hasSpeed ? position.speed : null,
      previousTimestamp: _lastAt,
      previousLatitude: _lastLat,
      previousLongitude: _lastLon,
    );
    if (rejection != GpsSampleRejection.none) return;

    // Only trust fixes with a real accuracy measurement that is good enough.
    if (!position.hasAccuracy || position.accuracy > maxAccuracyMeters) return;

    // Roll into a new calendar day when the tracking ran past midnight.
    final DateTime positionDay = DailyGpsSummary.dayOf(position.timestamp);
    if (positionDay != _day) {
      unawaited(
        _persistSafely(),
      ); // Persist yesterday (path included) before switching.
      _day = positionDay;
      final DailyGpsSummary? stored = store.summaryFor(_day);
      _dayKm = stored?.totalKm ?? 0;
      _dayMaxKmh = stored?.maxSpeedKmh ?? 0;
      _restoreLastPoint(stored);
      // A new calendar day starts its own step tally; yesterday's count was
      // captured by the persist above.
      _liveSteps = stored?.stepCount ?? 0;
      // Yesterday's path was captured by the synchronous part of the persist
      // above; today's route starts fresh, resuming any earlier session's
      // stored path for this same day.
      _dayPath = _pathOf(stored);
      _dayTrackPoints = _trackPointsOf(stored);
    }

    // Geometric jitter is the Doppler-independent half of the stationary
    // deadband. A movement no larger than the receiver's own accuracy cannot be
    // distinguished from parked-phone wander, even when it reports 2 km/h.
    final DateTime? lastAt = _lastAt;
    final double lastLat = _lastLat;
    final double lastLon = _lastLon;
    final double stepKm = lastAt == null
        ? 0
        : MotionMath.distanceKm(
            fromLat: lastLat,
            fromLon: lastLon,
            toLat: position.latitude,
            toLon: position.longitude,
          );
    final double stepMeters = stepKm * 1000;
    final bool geometryJitter =
        lastAt != null &&
        stepMeters < MotionTuning.stationaryJitterMeters &&
        position.accuracy.isFinite &&
        stepMeters <= position.accuracy * MotionTuning.gpsJitterAccuracyFactor;

    // Doppler speed, with impossible spikes (a GPS glitch reports hundreds of
    // km/h in a stationary car) ignored rather than trusted.
    final double reportedKmh = position.hasSpeed
        ? math.max(0, position.speed * 3.6)
        : 0;
    final bool speedPlausible = reportedKmh <= maxPlausibleSpeedKmh;
    final bool speedBelowDeadband =
        speedPlausible &&
        reportedKmh < stationarySpeedDeadbandKmh &&
        position.hasSpeed;
    // A parked phone reports near-zero speed *and* moves only a few metres.
    // Requiring both keeps a genuine long outage (whose first fix back is also
    // at 0 km/h) from being mistaken for jitter.
    final bool stationaryJitter =
        stepMeters < MotionTuning.stationaryJitterMeters &&
        (geometryJitter || speedBelowDeadband);
    // The deadbanded value is the only speed the live readout, the analyzer and
    // the persisted fix see. A spike rejected here must not reappear as a
    // maneuver in history, and a parked phone reporting Doppler drift must not
    // show a moving readout. Implausible speeds leave the last good reading
    // untouched rather than inventing a value.
    final double effectiveSpeedMps =
        stationaryJitter || !speedPlausible || !position.hasSpeed
        ? 0
        : MotionMath.deadbandedSpeedMps(
            position.speed,
            hasSpeed: position.hasSpeed,
          );
    if (speedPlausible && position.hasSpeed) {
      _currentKmh = effectiveSpeedMps * 3.6;
    }
    if (position.hasSpeed) {
      _motion.observeSpeed(effectiveSpeedMps);
      _behavior?.observeSpeed(effectiveSpeedMps, at: position.timestamp);
      stationaryDetector?.observeSpeed(effectiveSpeedMps);
    }

    _lastAt = position.timestamp;
    _lastLat = position.latitude;
    _lastLon = position.longitude;
    _dirty = true;
    _appendPathPoint(
      RoutePoint(
        latitude: position.latitude,
        longitude: position.longitude,
        at: position.timestamp,
      ),
    );
    _appendTrackPoint(
      TrackPoint.fromPosition(
        position,
        activityHint?.call() ?? '',
        steps: takeSteps?.call(),
        speedMps: position.hasSpeed ? effectiveSpeedMps : null,
      ),
    );

    // Hand the accepted fix to the Phase-2 live telemetry engine (speed
    // smoother, score, turns, congestion, eco, auto-parking, idle saver).
    onFix?.call(
      position,
      position.hasSpeed ? position.speed : effectiveSpeedMps,
      position.accuracy,
    );

    // An accepted fix is the end of the outage, so judge the skipped span
    // while the window is still known. A fix that the accuracy gate already
    // rejected never gets here — a poor-quality "first fix back" keeps the
    // window open for the next, usable one.
    final bool afterOutage = _outage;
    _outage = false;

    if (lastAt != null && position.timestamp.isAfter(lastAt)) {
      // A zero/negative duration cannot represent travel: two fixes stamped in
      // the same instant are a corrupt feed (or a test clock), so they may draw
      // a vertex but must never add distance or a max-speed reading.
      final Duration gap = position.timestamp.difference(lastAt);
      // Across an outage the gap *is* the measurement: the Haversine span
      // between the last known position and the new one is recovered only
      // when it implies a plausible drive (see [GapRecoveryService]), and the
      // inertial estimate may vouch for the window when the crossing itself
      // is refused. Every other step follows the ordinary fix-to-fix rules.
      final double countedKm = afterOutage
          ? (stationaryJitter
                ? 0.0
                : _outageRecoveryKm(stepKm, gap, lastAt, position.timestamp))
          : (!stationaryJitter &&
                stepKm * 1000 >= minStepMeters &&
                _countsAsTravel(stepKm, gap, lastAt))
          ? stepKm
          : 0.0;
      if (countedKm > 0) {
        _dayKm += countedKm;
      }
    }

    if (speedPlausible && !speedBelowDeadband) {
      // Indoor GPS drift reports a high Doppler speed while the device is
      // stationary: the fix-to-fix step is (near) zero, so it never counts
      // as travel. Such a reading must not poison the day's max speed.
      final bool realMotion =
          lastAt != null &&
          position.timestamp.isAfter(lastAt) &&
          stepMeters >= minStepMeters;
      if (realMotion) {
        // Only credit a max-speed reading backed by real movement, so indoor
        // GPS drift (high reported speed, no distance) cannot spike it.
        // A sustained-speed (3 s) gate is intentionally NOT applied here: the
        // daily tracker already rejects non-travel fixes above, and applying
        // a wall-clock gate would drop legitimate short bursts; the adaptive
        // layer (StationaryIdleDetector) handles zero-motion suppression.
        if (_currentKmh > _dayMaxKmh) {
          _dayMaxKmh = _currentKmh;
        }
      }
    }
    unawaited(_persistSafely());
    _notify();
  }

  /// Whether the geometric step between the last accepted fix and this one is
  /// travel that belongs in today's total.
  ///
  /// Steps that span a *known* outage never reach this — they are judged only
  /// by [_recoversGap]. For everything else:
  ///
  /// * A physically impossible step (one implying a speed above
  ///   [maxPlausibleSpeedKmh]) is a GPS jump, never travel.
  /// * A gap within [maxFixGap] is normal sampling — the fix-to-fix distance
  ///   already bridges short tunnel outages, because the session is never
  ///   paused or reset while the stream is silent.
  /// * A longer gap is a real outage and is bridged only up to [maxBridgedGap]
  ///   and only when the motion signal saw the device moving after [since].
  bool _countsAsTravel(double stepKm, Duration gap, DateTime since) {
    if (gap >= minSpeedSampleWindow) {
      final double impliedKmh = stepKm / (gap.inMilliseconds / 3600000.0);
      if (!impliedKmh.isFinite || impliedKmh > maxPlausibleSpeedKmh) {
        return false;
      }
    }
    if (gap <= maxFixGap) return true;
    if (gap > maxBridgedGap) return false;
    final DateTime? motionAt = _motion.lastMotionAt;
    return motionAt != null && motionAt.isAfter(since);
  }

  /// How much distance an **outage** span ([noteOutage]) adds back to the
  /// day's total. The geometric crossing is judged by [GapRecoveryService]
  /// (implied average speed ≤ its ceiling); when that refuses — a bad first
  /// fix back, or an out-and-back through a tunnel whose endpoints nearly
  /// coincide — the inertial estimate for the same window is judged by the
  /// same rule and, if plausible, is what gets appended. Both witnesses must
  /// clear the speed gate; neither clearing it means the span is written off.
  double _outageRecoveryKm(
    double stepKm,
    Duration gap,
    DateTime from,
    DateTime to,
  ) {
    final GapVerdict crossing = _gapRecovery.judge(
      gap: gap,
      crossingKm: stepKm,
    );
    if (crossing.recovered && stepKm * 1000 >= minStepMeters) {
      return crossing.recoveredKm;
    }
    final GapVerdict inertial = _gapRecovery.judge(
      gap: gap,
      crossingKm: _deadReckoning.displacementKmBetween(from, to),
    );
    return inertial.recoveredKm;
  }

  /// Appends the inertial estimate of an outage window that will never see a
  /// resuming fix (the session ended while the outage was still open). Judged
  /// by the same plausible-speed rule as every other recovery, and marked
  /// dirty so the final persist picks it up.
  void _applyInertialOutage(DateTime from, DateTime to) {
    final GapVerdict verdict = _gapRecovery.judge(
      gap: to.difference(from),
      crossingKm: _deadReckoning.displacementKmBetween(from, to),
    );
    if (verdict.recoveredKm <= 0) return;
    _dayKm += verdict.recoveredKm;
    _dirty = true;
  }

  /// Re-seeds the last accepted fix from [stored] so a restarted service can
  /// resume an in-progress trip instead of starting the next fix from scratch.
  /// A live fix always wins.
  void _restoreLastPoint(DailyGpsSummary? stored) {
    if (_lastAt != null) return;
    final double? lat = stored?.lastLatitude;
    final double? lon = stored?.lastLongitude;
    final DateTime? at = stored?.lastFixAt;
    if (lat == null || lon == null || at == null) return;
    _lastLat = lat;
    _lastLon = lon;
    _lastAt = at;
  }

  /// Never throws: a failed write must not take down the position listener.
  Future<void> _persistSafely() async {
    try {
      await _saveDay(_day);
    } catch (_) {
      // Storage unavailable (closed box / full disk); the next fix retries.
    }
  }

  /// Announces a metric change to `changes` listeners.
  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  /// Resets the counters at local midnight even when no fix crosses it
  /// (stationary phone ⇒ the filtered stream stays silent all night).
  void _scheduleMidnightRollover() {
    _midnightTimer?.cancel();
    final DateTime now = DailyGpsSummary.dayOf(DateTime.now());
    final DateTime nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(nextMidnight.difference(DateTime.now()), () {
      unawaited(_midnightRollover());
    });
  }

  /// Flushes the day's metrics on a fixed cadence while tracking, so an app
  /// kill (or a battery pull) between fixes loses seconds of travel at most.
  void _startPersistTimer() {
    _persistTimer?.cancel();
    _persistTimer = Timer.periodic(flushEvery, (_) {
      if (!_dirty) return;
      unawaited(_persistSafely());
    });
  }

  void _cancelTimers() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
    _persistTimer?.cancel();
    _persistTimer = null;
  }

  /// Finalises the finished day and zeroes the counters for the new one.
  Future<void> _midnightRollover() async {
    final DateTime today = DailyGpsSummary.dayOf(DateTime.now());
    if (today != _day) {
      await _rolloverTo(today);
    }
    if (_tracking) {
      _scheduleMidnightRollover(); // Arm the following midnight.
    }
    _notify();
  }

  /// Switches the running totals to [newDay], flushing the finished day first
  /// when this run measured something (never overwrites a stored day with a
  /// fresh service's zeroes).
  Future<void> _rolloverTo(DateTime newDay) async {
    final bool hasLiveSession =
        _tracking || _dirty || _dayKm > 0 || _dayMaxKmh > 0;
    if (hasLiveSession) {
      await _persistSafely(); // Best effort: never breaks the rollover.
    }
    _day = newDay;
    final DailyGpsSummary? stored = store.summaryFor(newDay);
    _dayKm = stored?.totalKm ?? 0;
    _dayMaxKmh = stored?.maxSpeedKmh ?? 0;
    _restoreLastPoint(stored);
    _liveSteps = stored?.stepCount ?? 0;
    // The finished day's path went to disk in the persist above (its summary
    // is built synchronously); the new day's route starts fresh.
    _dayPath = _pathOf(stored);
    _dayTrackPoints = _trackPointsOf(stored);
    _currentKmh = 0;
  }

  Future<void> _saveDay(DateTime day) {
    final DateTime? lastAt = _lastAt;
    // Smoothing happens here — on the way to disk — so trip history never
    // stores raw jitter. The summary is built synchronously before the
    // (async) write, so an unawaited persist (rollover, flush) always
    // captures the path as it was at call time.
    final List<RoutePoint>? path = _dayPath.isEmpty
        ? null
        : _smoother.smooth(_dayPath);
    final List<TrackPoint>? track = _dayTrackPoints.isEmpty
        ? null
        : List<TrackPoint>.unmodifiable(_dayTrackPoints);
    final _Breakdown breakdown = trackBreakdown && track != null
        ? _breakdownOf(day, track)
        : const _Breakdown.zero();
    return store.save(
      DailyGpsSummary(
        date: day,
        totalKm: _dayKm,
        maxSpeedKmh: _dayMaxKmh,
        lastLatitude: lastAt == null ? null : _lastLat,
        lastLongitude: lastAt == null ? null : _lastLon,
        lastFixAt: lastAt,
        path: path,
        trackPoints: track,
        walkKm: breakdown.walkKm,
        runKm: breakdown.runKm,
        vehicleKm: breakdown.vehicleKm,
        walkDurationSeconds: breakdown.walkSeconds,
        runDurationSeconds: breakdown.runSeconds,
        vehicleDurationSeconds: breakdown.vehicleSeconds,
        // With a live feed the day's steps are the hardware's own count,
        // including indoor walking that produced no fix; without one they can
        // only come from the per-fix track (the plain GPS tracker's path).
        stepCount: stepIncrements != null ? _liveSteps : breakdown.steps,
      ),
    );
  }

  /// Recomputes the day's walk / run / vehicle distance and duration from the
  /// same classification the Motion history screen renders.
  ///
  /// Recomputing (rather than accumulating) is what makes the *persisted*
  /// breakdown self-healing: a restart, a decimation pass or a late step sample
  /// can never double-count, because the stored numbers are always a pure
  /// function of the day's stored fixes.
  _Breakdown _breakdownOf(DateTime day, List<TrackPoint> points) {
    final DailyMotionSummary motion = const MotionClassifierService().classify(
      date: day,
      points: points,
    );
    return _Breakdown(
      walkKm: motion.walkingDistanceKm,
      runKm: motion.runningDistanceKm,
      vehicleKm: motion.vehicleDistanceKm,
      walkSeconds: motion.walkingDuration.inSeconds,
      runSeconds: motion.runningDuration.inSeconds,
      vehicleSeconds: motion.vehicleDuration.inSeconds,
      steps: motion.stepCount,
    );
  }

  /// Copies [stored]'s classified track (a day restored from disk) or starts
  /// empty.
  static List<TrackPoint> _trackPointsOf(DailyGpsSummary? stored) =>
      List<TrackPoint>.of(stored?.trackPoints ?? const <TrackPoint>[]);

  /// Copies [stored]'s route (a day restored from disk) or starts empty.
  static List<RoutePoint> _pathOf(DailyGpsSummary? stored) =>
      List<RoutePoint>.of(stored?.path ?? const <RoutePoint>[]);

  /// Appends one accepted fix to today's recorded path, halving the list
  /// (every other vertex) whenever it reaches [maxPathPoints] so a long
  /// high-cadence day stays bounded. The per-vertex timestamps survive
  /// decimation, so the smoother's per-step dt still reflects real spacing.
  void _appendPathPoint(RoutePoint point) {
    if (_dayPath.length >= maxPathPoints) {
      _dayPath = <RoutePoint>[
        for (int i = 0; i < _dayPath.length; i += 2) _dayPath[i],
      ];
    }
    _dayPath.add(point);
  }

  /// Appends one accepted fix to today's classified track, halving the list
  /// (every other entry) when it reaches [maxTrackPoints]. Entries carry their
  /// own coordinates and timestamp, so decimation never breaks their meaning.
  ///
  /// **Step counts are folded, never dropped.** A dropped entry's steps are
  /// carried into the *next* surviving entry, which is exactly the interval it
  /// belongs to (the survivor's own bucket starts at the previous survivor), so
  /// the day's walking/running totals and the classifier's cadence windows stay
  /// identical to what an undecimated record would have produced.
  void _appendTrackPoint(TrackPoint point) {
    if (_dayTrackPoints.length >= maxTrackPoints) {
      final List<TrackPoint> halved = <TrackPoint>[];
      int carried = 0;
      bool carriedMeasured = false;
      for (int i = 0; i < _dayTrackPoints.length; i++) {
        final TrackPoint current = _dayTrackPoints[i];
        final int? steps = current.steps;
        if (steps != null) {
          carriedMeasured = true;
          carried += steps;
        }
        if (i.isEven) {
          halved.add(carriedMeasured ? current.withSteps(carried) : current);
          carried = 0;
          carriedMeasured = false;
        }
      }
      if (carriedMeasured && halved.isNotEmpty) {
        // A trailing dropped entry with no successor: fold its steps into the
        // last survivor rather than losing them from the day's total.
        halved[halved.length - 1] = halved.last.withSteps(
          (halved.last.steps ?? 0) + carried,
        );
      }
      _dayTrackPoints = halved;
    }
    _dayTrackPoints.add(point);
  }

  /// Default geofence radius for matching a recorded stopover to a saved place.
  static const double placeVisitRadiusMeters = 120;

  /// Summarises how often the user stopped at a saved place.
  ///
  /// Each day's stored fixes are classified with the same
  /// [MotionClassifierService] the Motion history screen uses, and every
  /// stationary stopover whose centroid falls within [radiusMeters] of the
  /// saved coordinate counts as one visit. Passing traffic, walks and drives
  /// never count — only recorded stops (the segments the classifier keeps as
  /// stopovers, at least the stopover threshold long). [PlaceVisitStats.lastVisitedAt]
  /// is the end of the most recent matching stopover, i.e. the last instant the
  /// device was recorded at that place.
  ///
  /// Pure and derived — it reads the summaries already stored in memory and
  /// adds no Hive key or schema. Older summaries that only carry a smoothed
  /// `path` are lifted back into [TrackPoint]s so their history remains
  /// searchable.
  static PlaceVisitStats visitStatsForPlace({
    required Iterable<DailyGpsSummary> days,
    required double latitude,
    required double longitude,
    double radiusMeters = placeVisitRadiusMeters,
  }) {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        !radiusMeters.isFinite ||
        radiusMeters <= 0) {
      return PlaceVisitStats.none(radiusMeters: radiusMeters);
    }
    final double radiusKm = radiusMeters / 1000;
    const MotionClassifierService classifier = MotionClassifierService();
    int visits = 0;
    DateTime? lastVisited;

    for (final DailyGpsSummary day in days) {
      final List<TrackPoint> points = _classifiablePointsOf(day);
      if (points.length < 2) continue;
      final DailyMotionSummary motion = classifier.classify(
        date: day.date,
        points: points,
      );
      for (final TripSegment segment in motion.segments) {
        if (segment.type != MotionType.stationary || segment.points.isEmpty) {
          continue;
        }
        double sumLat = 0;
        double sumLon = 0;
        for (final TrackPoint point in segment.points) {
          sumLat += point.latitude;
          sumLon += point.longitude;
        }
        final int count = segment.points.length;
        final double distanceKm = haversineKm(
          latitude,
          longitude,
          sumLat / count,
          sumLon / count,
        );
        if (distanceKm > radiusKm) continue;
        visits++;
        final DateTime visitedAt = segment.endTime;
        if (lastVisited == null || visitedAt.isAfter(lastVisited)) {
          lastVisited = visitedAt;
        }
      }
    }

    return PlaceVisitStats(
      totalVisits: visits,
      lastVisitedAt: lastVisited,
      radiusMeters: radiusMeters,
    );
  }

  /// The fixes to classify for [day]: its tracked points when present,
  /// otherwise the legacy smoothed path lifted back into [TrackPoint]s.
  static List<TrackPoint> _classifiablePointsOf(DailyGpsSummary day) {
    final List<TrackPoint>? stored = day.trackPoints;
    if (stored != null && stored.isNotEmpty) return stored;
    return <TrackPoint>[
      for (final RoutePoint point in day.path ?? const <RoutePoint>[])
        TrackPoint.fromRoutePoint(point),
    ];
  }

  /// Great-circle distance between two coordinates, in kilometres (Haversine).
  static double distanceKmBetween(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) => haversineKm(lat1, lon1, lat2, lon2);
}

/// Visit summary for one saved place, derived from AutoMotion's daily history.
class PlaceVisitStats {
  const PlaceVisitStats({
    required this.totalVisits,
    this.lastVisitedAt,
    this.radiusMeters = DailyTrackEngine.placeVisitRadiusMeters,
  });

  /// No recorded visits.
  const PlaceVisitStats.none({
    this.radiusMeters = DailyTrackEngine.placeVisitRadiusMeters,
  }) : totalVisits = 0,
       lastVisitedAt = null;

  /// Number of recorded stopovers inside the geofence.
  final int totalVisits;

  /// End of the most recent matching stopover, or `null` when there are none.
  final DateTime? lastVisitedAt;

  /// Geofence radius used to match stopover centroids, in metres.
  final double radiusMeters;

  /// Whether at least one recorded visit matched.
  bool get hasVisits => totalVisits > 0;
}

/// The day's three measured categories, ready for `DailyGpsSummary`.
///
/// A tiny value type on purpose: it keeps `_saveDay` a single expression and
/// makes "nothing measured" explicit (`zero`) instead of seven loose locals.
class _Breakdown {
  const _Breakdown({
    required this.walkKm,
    required this.runKm,
    required this.vehicleKm,
    required this.walkSeconds,
    required this.runSeconds,
    required this.vehicleSeconds,
    required this.steps,
  });

  const _Breakdown.zero()
    : walkKm = 0,
      runKm = 0,
      vehicleKm = 0,
      walkSeconds = 0,
      runSeconds = 0,
      vehicleSeconds = 0,
      steps = 0;

  final double walkKm;
  final double runKm;
  final double vehicleKm;
  final int walkSeconds;
  final int runSeconds;
  final int vehicleSeconds;

  /// Steps measured on foot today — the number `walkKm` and `runKm` are
  /// derived from, persisted so the totals survive without replaying the track.
  final int steps;
}
