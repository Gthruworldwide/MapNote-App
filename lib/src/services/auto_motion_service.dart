import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../core/motion/stationary_idle_detector.dart';
import '../data/local/auto_motion_data_source.dart';
import 'daily_track_engine.dart';
import 'dead_reckoning_service.dart';
import 'foreground_tracking_service.dart';
import 'fused_location_service.dart';
import 'gap_recovery_service.dart';
import 'live_telemetry_engine.dart';
import 'location_hub.dart';
import 'location_service.dart';
import 'motion_profiler.dart';
import 'motion_signal.dart';
import 'polyline_smoother.dart';
import 'sampling_target.dart';
import 'step_counter_service.dart';

export 'daily_track_engine.dart' show TrackStartFailure;

/// Phase-1 AutoMotion tracker: while enabled it records today's total
/// distance (km), the current speed, today's max speed (km/h) and the day's
/// recorded route, and stores one daily summary (keyed `YYYY-MM-DD`) in the
/// `auto_motion_box` Hive box.
///
/// It also owns the **pedometer**: a [StepMeter] is drained once per accepted
/// fix, so each recorded point carries the steps taken since the previous one.
/// That is what lets classification tell walking and running apart from riding
/// without guessing from GPS speed, and it is what fills the persisted
/// walk / run / vehicle breakdown (`DailyGpsSummary.walkKm` and friends).
///
/// A second, live subscription to the pedometer's deltas keeps today's step
/// total moving even when **no fix is accepted** (walking indoors): those steps
/// have no coordinates, but they are still steps the hardware measured.
///
/// All measurement logic is shared with the GPS tracker through
/// [DailyTrackEngine]; this façade keeps AutoMotion's own storage box and
/// settings switch so the two features retain independent lifecycles.
///
/// It also **owns the transition into the background**: [start] brings the
/// native [ForegroundTrackingService] up (`LocationTrackingService`, the
/// `foregroundServiceType="location"` service declared in the manifest) and
/// [stop] takes it back down. The service is shared with the daily GPS tracker,
/// so the teardown consults [otherTrackerRecording] before stopping it — the
/// binding lives here, next to the trip it protects, instead of only in the
/// widget-layer controller that happens to call [start] today.
class AutoMotionService implements SamplingTarget {
  AutoMotionService({
    required this.dailyStore,
    MotionSignal? motion,
    GapRecoveryService? gapRecovery,
    DistanceEstimator? deadReckoning,
    PolylineSmoother? smoother,
    MotionBehaviorAnalyzer? behavior,
    StationaryIdleDetector? stationaryDetector,
    String Function()? activityHint,
    StepCounterService? stepCounter,
    this._foreground,
    this._otherTrackerRecording,
    this._fused,
    this._hub,
    this.telemetry,
    Duration flushEvery = persistInterval,
  }) : _stepCounter = stepCounter,
       _engine = DailyTrackEngine(
         store: dailyStore,
         maxAccuracyMeters: 20,
         motion: motion,
         stationaryDetector: stationaryDetector ?? StationaryIdleDetector(),
         gapRecovery: gapRecovery,
         deadReckoning: deadReckoning,
         smoother: smoother,
         behavior: behavior,
         flushEvery: flushEvery,
         activityHint: activityHint,
         // Drained once per accepted fix (single source of truth).
         takeSteps: stepCounter?.drain,
         // Live deltas too, so walking indoors — with no accepted fix — still
         // reaches today's step counter.
         stepIncrements: stepCounter?.increments,
         // AutoMotion's dashboard, aggregates and export all read the
         // persisted three-category breakdown, so this tracker computes it.
         trackBreakdown: true,
         onFix: telemetry == null
             ? null
             : (Position position, double speedMps, double accuracy) {
                 final double? heading =
                     position.heading.isFinite &&
                         (position.heading != 0 || position.headingAccuracy > 0)
                     ? position.heading
                     : null;
                 unawaited(
                   telemetry.observeFix(
                     latitude: position.latitude,
                     longitude: position.longitude,
                     speedKmh: speedMps * 3.6,
                     timestamp: position.timestamp,
                     accuracyMeters: accuracy,
                     headingDeg: heading,
                   ),
                 );
               },
       );

  /// Phase-2 reactive telemetry engine; `null` in legacy unit tests that do
  /// not wire it.
  final LiveTelemetryEngine? telemetry;

  StreamSubscription<int>? _telemetryStepsSub;
  bool _idleRelaxed = false;

  /// Persistence for daily metrics.
  final AutoMotionDataSource dailyStore;

  /// Hardware pedometer bridge; `null` in tests and on devices without one.
  final StepCounterService? _stepCounter;

  /// The Android foreground service that keeps this tracker alive while
  /// MapNote is backgrounded; `null` in unit tests, which must not touch the
  /// platform channel.
  final ForegroundTrackingService? _foreground;

  /// Whether the shared foreground service is still needed after this tracker
  /// stops — true while the daily GPS tracker is recording (see
  /// [syncTrackingForegroundService]). `null` means "nothing else records".
  final bool Function()? _otherTrackerRecording;

  /// Stationary/idle detector used to throttle GPS during zero-motion periods.
  StationaryIdleDetector get stationaryDetector => _engine.stationaryDetector!;

  final DailyTrackEngine _engine;

  /// Fused high ⇄ network fallback for the live platform stream; `null` in
  /// unit tests that inject streams, where the plain settings apply.
  final FusedLocationService? _fused;

  /// The app-wide single location client (see [LocationHub]); `null` in unit
  /// tests that drive injected streams directly.
  final LocationHub? _hub;

  /// Whether this tracker currently holds a hub registration.
  bool _hubHeld = false;

  /// The [LocationService] the live platform stream was opened with — `null`
  /// when a test injected the stream, which [setPowerMode] then leaves alone.
  LocationService? _activeLocations;

  /// The OS provider-status feed the live session was opened with, so a
  /// power-mode or sampling re-open hands the same "GPS off/on" evidence to
  /// the fused fallback.
  Stream<ServiceStatus>? _activeStatus;

  /// Accuracy mode of the live stream: true once MapNote has been backgrounded
  /// during this session (starts false — tracking begins with the app visible).
  bool _backgrounded = false;

  /// Adaptive-sampling overrides for the live stream (see [applySampling]):
  /// `null` means "use the fixed 5 s / 10 m baseline", and `false` means
  /// "no transport-speed exception to the background accuracy cap".
  Duration? _sampleInterval;
  LocationAccuracy? _sampleAccuracy;
  int? _sampleDistanceFilter;
  bool _transportSpeed = false;

  /// Whether the adaptive profile has closed the platform stream (see
  /// [applySampling]'s `paused`). The session stays live — tallies, the last
  /// fix and the outage window all survive — but nothing is subscribed, so the
  /// receiver can enter hardware sleep.
  bool _streamPaused = false;

  /// While tracking, the day's metrics are flushed on this cadence
  /// (see [DailyTrackEngine.persistInterval]).
  static const Duration persistInterval = DailyTrackEngine.persistInterval;

  /// The fixed baseline request interval when no adaptive profile is active.
  static const Duration defaultInterval = Duration(seconds: 5);

  TrackStartFailure _failure = TrackStartFailure.none;

  /// Reason the most recent [start] call failed, or [TrackStartFailure.none]
  /// when tracking is live / the last start succeeded.
  TrackStartFailure get failure => _failure;

  /// True while the position stream is attached.
  bool get isTracking => _engine.isTracking;

  /// Total distance recorded today (past sessions + this run), in km.
  double get totalDistanceKm => _engine.totalDistanceKm;

  /// Highest speed recorded today, in km/h.
  double get maxSpeedKmh => _engine.maxSpeedKmh;

  /// Speed of the most recent accepted fix, in km/h.
  double get currentSpeedKmh => _engine.currentSpeedKmh;

  /// Steps counted by the pedometer since this trip began (0 without one).
  int get stepsThisSession => _stepCounter?.totalSteps ?? 0;

  /// Steps counted today by the hardware pedometer — including indoor walking
  /// that produced no GPS fix (0 without a pedometer).
  int get stepsToday => _engine.stepsToday;

  /// Whether [stepsToday] reflects a live pedometer feed (a device with no
  /// sensor keeps reading the persisted summary instead).
  bool get countsLiveSteps => _engine.countsLiveSteps;

  /// Re-attaches hardware sensors after app resume/permission changes.
  ///
  /// Best-effort: permission denial or missing sensor keeps GPS fallback.
  Future<void> refreshSensors() async {
    await _stepCounter?.refresh();
  }

  /// Raw accepted fixes recorded for the current day (unmodifiable snapshot).
  List<RoutePoint> get dayPath => _engine.dayPath;

  /// Today's route with GPS jitter smoothed away — what the dashboard draws
  /// and what [resyncFromStore]/the periodic flush persist to trip history.
  List<RoutePoint> get smoothedPath => _engine.smoothedPath;

  /// Emits after every accepted fix, and after the midnight rollover, so
  /// Settings / Home readouts repaint immediately instead of only when the
  /// toggle is flipped. Never errors and buffers nothing while unlistened.
  Stream<void> get changes => _engine.changes;

  /// Re-seeds today's tallies from the stored day, so an app restart never
  /// "loses" the morning's motion. Requires no platform channels.
  Future<void> resyncFromStore() => _engine.resyncFromStore();

  /// Starts listening for GPS fixes.
  ///
  /// [positions] overrides the geolocator stream (tests); otherwise permissions
  /// are checked through [locations] first. Returns whether the stream is live,
  /// and records the typed reason on [failure] when it is not.
  Future<bool> start({
    LocationService? locations,
    Stream<Position>? positions,
  }) async {
    if (_engine.isTracking) return true;
    await _engine.resyncFromStore();

    final Stream<Position> source;
    final Stream<ServiceStatus>? providerStatus;
    if (positions != null) {
      source = positions;
      providerStatus = null;
      _activeLocations = null;
      _activeStatus = null;
      _failure = TrackStartFailure.none;
    } else {
      final LocationService loc = locations ?? const LocationService();
      final TrackStartFailure failure = await _engine.resolveStartFailure(loc);
      if (failure != TrackStartFailure.none) {
        _failure = failure;
        return false;
      }
      _failure = TrackStartFailure.none;
      // The OS provider's own off/on report: this is what arms gap recovery
      // when GPS is switched off mid-trip and fixes resume afterwards, and
      // what promotes the fused fallback back to the high-accuracy tier.
      providerStatus = loc.serviceStatusStream();
      _activeLocations = loc;
      _activeStatus = providerStatus;
      // Shape the very first platform request with the profile the FSM already
      // holds, and honour a *paused* one outright. Opening the handle at the
      // unprofiled baseline and swapping it a tick later is not harmless: the
      // plugin registers the first request asynchronously (`checkLocationSettings`
      // → `requestLocationUpdates`), so a baseline handle closed before that
      // callback lands still registers afterwards, and nothing is left to remove
      // it. Measured on Android 15: the app held a `@+5s0ms HIGH_ACCURACY`
      // request for its whole lifetime while the FSM believed 15 s / medium.
      source = _streamPaused ? const Stream<Position>.empty() : _openFixes(loc);
    }

    await _engine.attach(source, serviceStatus: providerStatus);
    // The pedometer starts with the trip and re-baselines, so steps taken while
    // nothing was recording are never attributed to this session. `start()`
    // already requests the permission and opens the feed; calling `refresh()`
    // here would ask twice (two dialogs on a denial) and register the sensor
    // twice. Resume/post-grant reattachment goes through `refreshSensors()`.
    await _stepCounter?.start();
    await _telemetryStepsSub?.cancel();
    final LiveTelemetryEngine? live = telemetry;
    if (live != null) {
      _telemetryStepsSub = _stepCounter?.increments.listen((int delta) {
        unawaited(live.observeSteps(delta, DateTime.now()));
      });
    }
    // A live session without the native foreground service can only record
    // while MapNote is on screen: Android suspends a backgrounded app's
    // location and sensor callbacks. Starting it is therefore part of the
    // start contract, not something a caller must remember — the platform
    // channel bounds every call, and a refusal leaves the in-app session
    // running with `isRunning == false`, exactly as before.
    await _foreground?.sync(needed: true);
    return true;
  }

  /// Stops tracking and persists the day's metrics to Hive (flushed).
  ///
  /// Tallies stay in memory afterwards so the dashboard card does not drop to
  /// zero; the next [start] re-seeds them from the store.
  Future<void> stop() async {
    await _telemetryStepsSub?.cancel();
    _telemetryStepsSub = null;
    await _stepCounter?.stop();
    await _releaseHub();
    await _engine.detach();
    _activeStatus = null;
    // Only the last tracker out stops the shared foreground service: ending an
    // AutoMotion trip must not freeze a daily GPS track that is still running.
    await _foreground?.sync(needed: _otherTrackerRecording?.call() ?? false);
  }

  /// Records that GPS is (or has just been) unavailable — the OS provider was
  /// switched off or the platform stream failed — so the next accepted fix
  /// recovers whatever distance was skipped in between (gap recovery, see
  /// [DailyTrackEngine.noteOutage]). Wired automatically from the stream's
  /// error hook and the provider-status feed; exposed for callers and tests
  /// that observe an outage directly.
  void noteOutage() => _engine.noteOutage();

  /// Switches the live stream to the accuracy the app's visibility calls for:
  /// best available while MapNote is on screen, [LocationAccuracy.medium] —
  /// Android's `PRIORITY_BALANCED_POWER_ACCURACY`, the balanced-power tier —
  /// while it is backgrounded, so the receiver's duty cycle (and the battery)
  /// drops with the screen.
  ///
  /// Today's distance is flushed to Hive *before* the stream is re-opened and
  /// the new stream continues from the last accepted fix, so no background
  /// position state is dropped. Idempotent; a no-op when nothing is tracking
  /// or when a test injected the position stream.
  Future<void> setPowerMode({required bool backgrounded}) async {
    if (backgrounded == _backgrounded) return;
    _backgrounded = backgrounded;
    // Durability first: what is already measured must be on disk before the OS
    // gets a chance to throttle or kill the backgrounded app.
    await _engine.flush();
    final LocationService? locations = _activeLocations;
    if (!_engine.isTracking || locations == null) return;
    // A paused stream is owned by the FSM, not by visibility: backgrounding
    // only changes the tier a *live* stream would use. Reopening here would
    // re-register the OS client that idleStandby deliberately closed.
    if (_streamPaused) return;
    await _engine.reopen(_openFixes(locations));
  }

  /// Applies an adaptive-sampling profile (see `AdaptiveSamplingNotifier` and
  /// `AdaptiveEngineOrchestrator.profiles`): the minimum request interval, the
  /// accuracy tier, the movement filter and whether the stream should be closed
  /// outright, for how the device is moving and how much battery is left.
  ///
  /// [paused] is the orchestrator's `idleStandby` verdict: the session stays
  /// live (distance, max speed, the last accepted fix and the outage window all
  /// survive) but the platform subscription is **cancelled**, so the fused
  /// provider lets the GNSS receiver sleep. Merely asking less often would not
  /// achieve that — an open stream at any cadence is what the OS reports to the
  /// user as a background-location warning.
  ///
  /// A [LocationAccuracy.lowest] profile is the *stationary* tier — effectively
  /// paused sampling that the accelerometer classifier can wake again — and
  /// always wins, because a profile may lower accuracy but never raise it
  /// above what the power mode allows (see [_effectiveAccuracy]). The one
  /// exception is [transportSpeed]: a vehicle-speed profile keeps GPS-grade
  /// accuracy even while backgrounded, because at 30 m/s a balanced-power
  /// fix would bend the recorded path into chords. Idempotent: an unchanged
  /// profile never re-opens the stream.
  @override
  Future<void> applySampling({
    Duration? interval,
    LocationAccuracy? accuracy,
    int? distanceFilter,
    bool transportSpeed = false,
    bool paused = false,
  }) async {
    if (interval == _sampleInterval &&
        accuracy == _sampleAccuracy &&
        distanceFilter == _sampleDistanceFilter &&
        transportSpeed == _transportSpeed &&
        paused == _streamPaused) {
      return;
    }
    _sampleInterval = interval;
    _sampleAccuracy = accuracy;
    _sampleDistanceFilter = distanceFilter;
    _transportSpeed = transportSpeed;
    _streamPaused = paused;
    final LocationService? locations = _activeLocations;
    if (locations == null) return;
    // Same durability rule as [setPowerMode]: measured distance reaches disk
    // before the request cadence changes under the OS.
    await _engine.flush();
    // A paused profile detaches the stream entirely (see [_streamPaused]); a
    // detached engine is still "tracking", so resuming re-opens it without
    // restarting the session. With a hub wired in this *releases the OS
    // handle*, taking the app's client count to zero while idle.
    if (!_engine.isTracking) return;
    if (paused) {
      await _releaseHub();
      await _engine.reopen(const Stream<Position>.empty());
      return;
    }
    await _engine.reopen(_openFixes(locations));
  }

  /// Applies the Phase-2 idle power saver verdict from the telemetry engine:
  /// stationary speed for two minutes relaxes polling to 30 s, and
  /// accelerometer motion snaps it back to 1 s.
  Future<void> setIdlePowerSaver(bool relaxed) async {
    if (relaxed == _idleRelaxed) return;
    _idleRelaxed = relaxed;
    final LocationService? locations = _activeLocations;
    if (!_engine.isTracking || locations == null || _streamPaused) return;
    await _engine.flush();
    await _engine.reopen(_openFixes(locations));
  }

  /// Opens the platform position stream for the current power mode and
  /// sampling profile. When a [FusedLocationService] is wired in (the
  /// production wiring), the session also falls back to the low-power network
  /// tier whenever the high-accuracy receiver goes silent, and is promoted
  /// back when the OS reports GPS usable again — see [FusedLocationService].
  Stream<Position> _openFixes(LocationService locations) {
    void onError(Object _, StackTrace _) => noteOutage();
    final LocationHub? hub = _hub;
    if (hub != null) {
      // One shared OS client for the whole app. The hub serves the strongest
      // tier any consumer wants and re-opens its single handle when that
      // changes, so this tracker never registers a second one.
      _hubHeld = true;
      return hub.acquire(
        this,
        accuracy: _effectiveAccuracy,
        // The *effective* interval, not the profile's: a `null` interval would
        // collapse to the plugin's 5 s default inside the shared hub, which is
        // exactly the background poll the background tier exists to prevent.
        interval: _effectiveInterval,
        distanceFilter: _effectiveDistanceFilter,
      );
    }
    final FusedLocationService? fused = _fused;
    if (fused == null) {
      return locations.trackingPositionStream(
        settings: _streamSettings,
        onError: onError,
      );
    }
    return fused.track(
      highSettings: _streamSettings,
      networkSettings: LocationService.trackingSettingsFor(
        accuracy: _fallbackAccuracy,
        intervalDuration: _effectiveInterval,
        distanceFilter: _effectiveDistanceFilter,
      ),
      onError: onError,
      serviceStatus: _activeStatus,
    );
  }

  /// Drops this tracker's [LocationHub] registration if it holds one.
  ///
  /// Without it a paused or stopped tracker would keep the app registered on
  /// `FusedLocationProvider` even though nothing listens to the fixes.
  Future<void> _releaseHub() async {
    final LocationHub? hub = _hub;
    if (hub == null || !_hubHeld) return;
    _hubHeld = false;
    await hub.release(this);
  }

  /// Stream settings for the current power mode (see [setPowerMode]) and
  /// adaptive sampling profile (see [applySampling]).
  LocationSettings get _streamSettings => LocationService.trackingSettingsFor(
    accuracy: _effectiveAccuracy,
    intervalDuration: _effectiveInterval,
    distanceFilter: _effectiveDistanceFilter,
  );

  /// The request cadence the live stream runs with: the sampling profile's
  /// interval when the engine has dictated one, otherwise the fixed
  /// foreground baseline — or, once MapNote is backgrounded, the *background*
  /// tier (15 s), which asks the receiver far less often.
  Duration get _effectiveInterval =>
      _idleRelaxed
          ? LiveTelemetryEngine.idlePollingInterval
          : _sampleInterval ??
                (_backgrounded
                    ? LocationService.backgroundTrackingInterval
                    : defaultInterval);

  /// The movement filter the live stream runs with: the sampling profile's
  /// tier (the stationary tier's 50 m swallows jitter outright), or the
  /// fixed 10 m baseline while no profile is active — or, once MapNote is
  /// backgrounded, the background tier's 30 m, which ignores the
  /// micro-movement that would otherwise wake the receiver.
  int get _effectiveDistanceFilter =>
      _sampleDistanceFilter ??
      (_backgrounded
          ? LocationService.backgroundTrackingDistanceFilterMeters
          : LocationService.trackingDistanceFilterMeters);

  /// The accuracy the live stream asks for: the sampling profile's tier,
  /// capped at [LocationAccuracy.medium] — geolocator's name for Android's
  /// `PRIORITY_BALANCED_POWER_ACCURACY`, the balanced-power tier — while
  /// backgrounded. A profile may therefore lower accuracy (stationary →
  /// [LocationAccuracy.lowest]) but never spend more power than the
  /// visibility allows — except at transport speeds, where a coarse fix
  /// would bend the recorded path into chords ([transportSpeed]).
  LocationAccuracy get _effectiveAccuracy {
    final LocationAccuracy sampled = _sampleAccuracy ?? LocationAccuracy.high;
    if (!_backgrounded) return sampled;
    // The enum is ordered by precision, so a tier at or below `medium` is
    // already within the background budget.
    if (sampled.index <= LocationAccuracy.medium.index) return sampled;
    return _transportSpeed ? LocationAccuracy.high : LocationAccuracy.medium;
  }

  /// The fallback tier is one notch below the visible tier: Wi-Fi/cell fixes
  /// while on screen, coarse-only once backgrounded (both cost a fraction of
  /// a GPS lock).
  LocationAccuracy get _fallbackAccuracy =>
      _backgrounded ? LocationAccuracy.low : LocationAccuracy.medium;

  /// Consumes one fix (see [DailyTrackEngine.recordPosition]).
  void recordPosition(Position position) => _engine.recordPosition(position);
}
