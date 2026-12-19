import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderFamily;
import 'package:geolocator/geolocator.dart';
import 'package:hive_ce/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../data/local/hive_database.dart';
import '../data/local/auto_motion_data_source.dart';
import '../data/local/gps_daily_data_source.dart';
import '../data/local/parked_car_store.dart';
import '../data/local/road_hazard_repository.dart';
import '../data/remote/road_hazard_remote_data_source.dart';
import '../data/models/road_hazard.dart';
import '../data/local/place_local_data_source.dart';
import '../data/local/settings_repository.dart';
import '../data/models/agent_insight.dart';
import '../data/models/motion_snapshot.dart';
import '../data/models/backup_validator.dart';
import '../data/models/daily_gps_summary.dart';
import '../data/models/daily_motion_summary.dart';
import '../data/models/place.dart';
import '../data/models/track_point.dart';
import '../data/models/trip_segment.dart';
import '../data/remote/auth_service.dart';
import '../data/remote/drive_service.dart';
import '../data/remote/google_auth_service.dart';
import '../data/repositories/place_repository.dart';
import '../data/repositories/sync_repository.dart';
import '../../domain/science/behavioral_models.dart';
import '../services/weather_service.dart';
import '../services/session_refresh_service.dart';
import '../services/live_area_tracker.dart';
import '../data/models/live_area_state.dart';
import '../services/area_resolver_service.dart';
import '../data/services/sync_merge.dart';
import '../features/motion_analytics/data/ml_classifier_isolate.dart';
import '../features/motion_analytics/data/motion_event_mapper.dart';
import '../features/motion_analytics/domain/entities/motion_event.dart';
import '../features/automotion/domain/eco_score_model.dart';
import '../core/config/app_config.dart';
import '../core/config/preferred_nav_app.dart';
import '../core/memory/adaptive_profile_key_store.dart';
import '../core/memory/adaptive_profile_repository.dart';
import '../core/memory/self_diagnostic_monitor.dart';
import '../core/motion/activity_state_manager.dart';
import '../core/motion/motion_gate.dart';
import '../core/motion/stationary_idle_detector.dart';
import '../core/orchestrator/adaptive_engine_orchestrator.dart';
import '../core/security/device_lock_detector.dart';
import '../core/security/session_guard.dart';
import '../core/security/secure_session_token_store.dart';
import '../core/theme/solar_theme_engine.dart';
import '../services/adaptive_sampling_manager.dart';
import '../services/agent_service.dart';
import '../services/analytics_service.dart';
import '../services/app_health_logger.dart';
import '../services/app_logger.dart';
import '../services/app_observer_service.dart';
import '../services/auto_motion_service.dart';
import '../services/daily_track_engine.dart';
import '../services/background_sync_scheduler.dart';
import '../services/biometric_service.dart';
import '../services/dead_reckoning_service.dart';
import '../services/driving_event_locator.dart';
import '../services/dynamic_icon_service.dart';
import '../services/foreground_tracking_service.dart';
import '../services/fused_location_service.dart';
import '../services/gap_recovery_service.dart';
import '../services/osm_road_enricher_service.dart';
import '../services/road_awareness_engine.dart';
import '../services/road_hazard_sync_service.dart';
import '../services/speed_bump_detector.dart';
import '../services/gemini_client.dart';
import '../services/geocoding_service.dart';
import '../services/geoapify_client.dart';
import '../services/gps_tracker_service.dart';
import '../services/home_shortcut_service.dart';
import '../services/key_rotation_service.dart';
import '../services/live_telemetry_engine.dart';
import '../services/local_insight_engine.dart';
import '../services/location_hub.dart';
import '../services/location_service.dart';
import '../services/milestone_name_resolver.dart';
import '../services/motion_classifier_service.dart';
import '../services/motion_profiler.dart';
import '../services/motion_score.dart';
import '../services/motion_sensor_hub.dart';
import '../services/motion_signal.dart';
import '../services/polyline_smoother.dart';
import '../services/sampling_target.dart';
import '../services/manager_contact_service.dart';
import '../services/navigation_service.dart';
import '../services/route_milestones.dart';
import '../services/share_intent_service.dart';
import '../services/smart_clipboard_service.dart';
import '../services/step_counter_service.dart';
import '../services/transport_classifier.dart';

import '../../domain/gateways/safe_places_gateway.dart';
import '../../domain/gateways/safe_places_gateway_impl.dart';
import '../../domain/states/auth_session_state.dart';
import '../features/saved_places/presentation/providers/saved_places_providers.dart';

// ---------------------------------------------------------------------------
// Build-bound edition identity
// ---------------------------------------------------------------------------

/// Capabilities fixed at build time. This provider deliberately has no
/// consumer overridable at runtime: a release binary's edition is part of its
/// identity, not a preference.
///
/// Android is the AutoMotion edition only (the single `automotion` product
/// flavour), so the platform itself grants the capability even when the build
/// was launched without `--dart-define=MAPNOTE_EDITION=automotion`. Web and
/// desktop keep the build-defined edition, which defaults to the fail-closed
/// Work edition.
final Provider<EditionCapabilities> editionCapabilitiesProvider =
    Provider<EditionCapabilities>((Ref ref) {
  final bool onAndroid = !kIsWeb && Platform.isAndroid;
  final AppEdition edition =
      onAndroid ? AppEdition.automotion : AppConfig.appEdition;
  return EditionCapabilities(edition);
});

/// Single derived gate used by startup, sensors and UI. Watching this is
/// cheaper and clearer than re-deriving the edition in every consumer.
final Provider<bool> automotionAvailableProvider = Provider<bool>(
  (Ref ref) => ref.watch(editionCapabilitiesProvider).automotionEnabled,
);

// Storage & repositories
// ---------------------------------------------------------------------------

/// Opened in `main()` and overridden there; never used before the app runs.
final Provider<HiveDatabase> hiveDatabaseProvider = Provider<HiveDatabase>((
  Ref ref,
) {
  throw StateError('hiveDatabaseProvider must be overridden in main()');
});

final Provider<SettingsRepository> settingsRepositoryProvider =
    Provider<SettingsRepository>((Ref ref) {
      return SettingsRepository(ref.watch(hiveDatabaseProvider).settingsBox);
    });

/// Reactive first-launch flag used by [MapNoteApp] to choose the initial screen.
class LaunchStateController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).firstLaunch;

  void showWelcome() {
    state = true;
  }

  void completeWelcome() {
    state = false;
  }
}

final NotifierProvider<LaunchStateController, bool> launchStateProvider =
    NotifierProvider<LaunchStateController, bool>(LaunchStateController.new);

/// Whether this device already holds a signed-in session, read **locally**.
///
/// This is the "Remember Device" check used for startup routing: it never
/// touches the network, so an offline cold start with an expired access token
/// still counts as signed in. Two independent local sources are trusted:
///
///  * the cached profile written to Hive on the last successful sign-in
///    (`auth_user` / `is_logged_in`), and
///  * Supabase's own on-disk session (`currentSession` is a local read).
///
/// Only an explicit sign-out or a Global Data Reset clears these, so a failed
/// token refresh while offline can never bounce the user back to the welcome
/// screen.
final Provider<bool> persistedSessionProvider = Provider<bool>((Ref ref) {
  final SettingsRepository settings = ref.watch(settingsRepositoryProvider);
  if (settings.authUser != null || settings.isLoggedIn) return true;
  try {
    return Supabase.instance.client.auth.currentSession != null;
  } catch (_) {
    // Supabase not initialised (tests/desktop) or no session.
    return false;
  }
});

final Provider<PlaceLocalDataSource> placeLocalDataSourceProvider =
    Provider<PlaceLocalDataSource>((Ref ref) {
      return PlaceLocalDataSource(ref.watch(hiveDatabaseProvider));
    });

final Provider<PlaceRepository> placeRepositoryProvider =
    Provider<PlaceRepository>((Ref ref) {
      return PlaceRepository(ref.watch(placeLocalDataSourceProvider));
    });

/// Per-day GPS tracking summaries (dates → km / max speed), stored in Hive.
final Provider<GpsDailyDataSource> gpsDailyDataSourceProvider =
    Provider<GpsDailyDataSource>((Ref ref) {
      return GpsDailyDataSource(ref.watch(hiveDatabaseProvider).gpsDailyBox);
    });

/// Per-day AutoMotion metrics (dates → km / max speed), stored in Hive under
/// `auto_motion_box` keyed by `YYYY-MM-DD`.
final Provider<AutoMotionDataSource> autoMotionDataSourceProvider =
    Provider<AutoMotionDataSource>((Ref ref) {
      return AutoMotionDataSource(
        ref.watch(hiveDatabaseProvider).autoMotionBox,
      );
    });

// ---------------------------------------------------------------------------
// Services
// ---------------------------------------------------------------------------

final Provider<LocationService> locationServiceProvider =
    Provider<LocationService>((Ref ref) => const LocationService());

/// The single owner of MapNote's live OS location subscription.
///
/// Everything that wants position fixes — the two daily trackers and the Qibla
/// compass — acquires this hub instead of calling `getPositionStream` itself,
/// so the app registers **one** `FusedLocationProvider` client rather than one
/// per consumer. It is reference-counted: the moment the last consumer releases
/// (a tracked stop, or an idle pause) the handle is cancelled outright and the
/// receiver can sleep. See [LocationHub] and `AGENT_SKILLS.md` §6.
final Provider<LocationHub> locationHubProvider = Provider<LocationHub>((
  Ref ref,
) {
  final LocationHub hub = LocationHub(
    locations: ref.watch(locationServiceProvider),
  );
  ref.onDispose(hub.dispose);
  return hub;
});

/// The single subscriber to the native motion channel: it fans sensor samples
/// out to the trackers' movement signal, the transport-mode classifier and
/// the dead-reckoning engine, reference-counting the one platform stream so
/// the hardware only samples while at least one consumer runs.
final Provider<MotionSensorHub> motionSensorHubProvider =
    Provider<MotionSensorHub>((Ref ref) {
      final MotionSensorHub hub = MotionSensorHub();
      ref.onDispose(hub.dispose);
      return hub;
    });

/// Hardware pedometer bridge (single source of truth) over the `pedometer`
/// plugin.
///
/// The service owns platform permission checks/request, the hardware feed, and
/// absolute-to-delta conversion. One app-wide instance: the tracker starts and
/// stops it with its own lifecycle so the step counter is never sampled while
/// tracking is off.
final Provider<StepCounterService> stepCounterServiceProvider =
    Provider<StepCounterService>((Ref ref) {
      final StepCounterService service = StepCounterService();
      ref.onDispose(service.dispose);
      return service;
    });

/// Backward-compatible alias while callers migrate to [StepCounterService].
@Deprecated('Use stepCounterServiceProvider')
final Provider<StepCounterService> stepMeterProvider =
    stepCounterServiceProvider;

/// Movement evidence shared by the two daily trackers: an accelerometer-backed
/// sensor bridge on Android, inert elsewhere. The trackers refcount it, so the
/// accelerometer only samples while one of them is actually running. Draws
/// from [motionSensorHubProvider] so the shared hardware feed is never opened
/// twice.
final Provider<MotionSignal> motionSignalProvider = Provider<MotionSignal>(
  (Ref ref) => SensorMotionSignal(hub: ref.watch(motionSensorHubProvider)),
);

/// The gap-recovery rule (pure arithmetic, no streams): judged separately for
/// each outage span, so both trackers share one implementation.
final Provider<GapRecoveryService> gapRecoveryServiceProvider =
    Provider<GapRecoveryService>((Ref ref) => const GapRecoveryService());

/// Transport-mode classifier over the shared accelerometer feed.
final Provider<TransportClassifier> transportClassifierProvider =
    Provider<TransportClassifier>((Ref ref) {
      final TransportClassifier classifier = TransportClassifier(
        accelerometer: ref.watch(motionSensorHubProvider).accelerometer,
      );
      ref.onDispose(() => unawaited(classifier.dispose()));
      return classifier;
    });

/// The **idle detector**: the one place that decides "this device has not
/// moved for a while".
///
/// It is fed the gravity-free residual RMS of the transport classifier's
/// analysis windows (see [TransportClassifier.residualStream]) and the Doppler
/// speed of every accepted fix, and it publishes a single verdict: moving or
/// parked. The verdict is *evidence* for the adaptive engine — the
/// orchestrator decides what it means (see `AdaptiveEngineOrchestrator`).
///
/// One instance is shared by both daily trackers, so the two can never
/// disagree about whether the device is parked.
///
/// The thresholds match the classifier's own "still" bar
/// (`TransportClassifier.stationaryRms`): the wake-up threshold is *not*
/// higher than the motion threshold, so a device that is too restless to fall
/// asleep can always wake up again.
final Provider<StationaryIdleDetector> stationaryIdleDetectorProvider =
    Provider<StationaryIdleDetector>((Ref ref) {
      final StationaryIdleDetector detector = StationaryIdleDetector(
        motionThreshold: 0.28,
        wakeupThreshold: 0.28,
      );
      ref.onDispose(() => unawaited(detector.dispose()));
      return detector;
    });

/// Bridges the idle detector's verdict into the adaptive engine.
///
/// The detector is fed the gravity-free residual stream by
/// [AdaptiveTrackingStack] while either tracker records; the orchestrator
/// decides what "parked" means (a confirmed drive always wins over the idle
/// verdict). The bridge lives in its own provider so both tracker controllers
/// share one subscription and the verdict cannot be double-counted.
final Provider<StreamSubscription<MotionState>> idleOrchestratorBridgeProvider =
    Provider<StreamSubscription<MotionState>>((Ref ref) {
      final AdaptiveEngineOrchestrator orchestrator = ref.read(
        adaptiveEngineOrchestratorProvider,
      );
      final StationaryIdleDetector detector = ref.read(
        stationaryIdleDetectorProvider,
      );
      final StreamSubscription<MotionState> subscription = detector.stateChanges
          .listen((MotionState state) {
            if (!ref.mounted) return;
            orchestrator.observeIdle(state == MotionState.stationary);
          });
      ref.onDispose(() => unawaited(subscription.cancel()));
      return subscription;
    });

/// On-device motion analytics: the vehicle-frame classifier that turns the
/// accelerometer into hard brakes, harsh launches, sharp turns, speed bumps and
/// potholes.
///
/// Inference runs on a **dedicated background isolate**
/// (`IsolateMotionInferenceRunner`), rebuilt from `buildHeuristicMotionModel` —
/// the deterministic feature model that ships today. Point this provider at a
/// builder that loads a trained `.tflite` asset and the whole pipeline follows,
/// with no other change (see `MotionModel` for the tensor contract).
///
/// Its accelerometer feed is [motionGateProvider]'s **gated** stream, not the
/// raw hub: while the activity gate says "still or walking", no sample reaches
/// this classifier, so its 128-sample ring buffer never fills and the inference
/// isolate is never asked to run. Its lifecycle otherwise mirrors
/// [motionBehaviorAnalyzerProvider]: started and stopped with AutoMotion
/// tracking, and its stream is bridged into the analyzer.
final Provider<MLClassifierIsolate> mlClassifierIsolateProvider =
    Provider<MLClassifierIsolate>((Ref ref) {
      final MLClassifierIsolate classifier = MLClassifierIsolate.standard(
        accelerometer: ref.watch(motionGateProvider).gated,
      );
      ref.onDispose(classifier.dispose);
      return classifier;
    });

/// Driving-behavior profiler (harsh acceleration / hard braking) over the
/// same gated accelerometer feed, mirroring the classifier's construction.
///
/// GPS speed reaches the analyzer through the AutoMotion tracker's engine
/// (the engine fuses each fix's speed next to the motion signal), and the
/// vehicle gate through the classifier verdicts `AutoMotionController`
/// already distributes. Lifecycle ([MotionBehaviorAnalyzer.start]/[stop]) is
/// owned by that controller alongside the classifier's; [reset] happens when
/// a new trip starts, via [drivingEventsProvider].
///
/// The calibrated-frame classifier is fused in here: every maneuver
/// [mlClassifierIsolateProvider] classifies joins the analyzer's log through
/// [MotionBehaviorAnalyzer.observeDrivingEvent], which is what puts lateral and
/// vertical dynamics (turns, bumps, potholes) on the same list as the
/// longitudinal ones the speed timeline signs.
final Provider<MotionBehaviorAnalyzer> motionBehaviorAnalyzerProvider =
    Provider<MotionBehaviorAnalyzer>((Ref ref) {
      final MotionBehaviorAnalyzer analyzer = MotionBehaviorAnalyzer(
        accelerometer: ref.watch(motionGateProvider).gated,
      );
      final StreamSubscription<MotionEvent> classified = ref
          .watch(mlClassifierIsolateProvider)
          .onEvent
          .listen((MotionEvent event) {
            if (!ref.mounted) return;
            final DrivingEvent? driving = toDrivingEvent(event);
            // Smooth driving is a state, not a maneuver: it has no place in a
            // log of things that happened.
            if (driving != null) analyzer.observeDrivingEvent(driving);
          });
      ref.onDispose(classified.cancel);
      ref.onDispose(analyzer.stop);
      return analyzer;
    });

/// Inertial dead reckoning over the shared accelerometer/gyroscope feeds —
/// the fallback witness for outage spans the Haversine crossing cannot vouch
/// for.
final Provider<DeadReckoningService> deadReckoningServiceProvider =
    Provider<DeadReckoningService>((Ref ref) {
      final MotionSensorHub hub = ref.watch(motionSensorHubProvider);
      return DeadReckoningService(
        accelerometer: hub.accelerometer,
        gyroscope: hub.gyroscope,
      );
    });

/// Fused high-accuracy ⇄ low-power-network fallback for the trackers' live
/// platform streams.
final Provider<FusedLocationService> fusedLocationServiceProvider =
    Provider<FusedLocationService>((Ref ref) {
      return FusedLocationService(
        locationService: ref.watch(locationServiceProvider),
      );
    });

/// Phase-1 daily GPS tracker (distance + max speed while the app is open).
final Provider<GpsTrackerService> gpsTrackerProvider =
    Provider<GpsTrackerService>((Ref ref) {
      return GpsTrackerService(
        dailyStore: ref.watch(gpsDailyDataSourceProvider),
        motion: ref.watch(motionSignalProvider),
        gapRecovery: ref.watch(gapRecoveryServiceProvider),
        deadReckoning: ref.watch(deadReckoningServiceProvider),
        fused: ref.watch(fusedLocationServiceProvider),
        hub: ref.watch(locationHubProvider),
        stationaryDetector: ref.watch(stationaryIdleDetectorProvider),
      );
    });

/// Hive-backed store for the auto-detected parked car.
final Provider<ParkedCarStore> parkedCarStoreProvider =
    Provider<ParkedCarStore>((Ref ref) {
      return HiveParkedCarStore(
        ref.watch(hiveDatabaseProvider).autoMotionBox,
      );
    });

/// Offline road-hazard and Overpass-tile storage over Hive.
final Provider<RoadHazardRepository> roadHazardRepositoryProvider =
    Provider<RoadHazardRepository>((Ref ref) {
      final HiveDatabase database = ref.watch(hiveDatabaseProvider);
      return RoadHazardRepository(
        hazardsBox: database.roadHazardsBox,
        tilesBox: database.roadTilesBox,
        pendingReportsBox: database.pendingHazardReportsBox,
      );
    });

/// Supabase remote access for PostGIS road-hazard RPC + upward sync.
final Provider<RoadHazardRemoteDataSource> roadHazardRemoteDataSourceProvider =
    Provider<RoadHazardRemoteDataSource>((Ref ref) {
      return const RoadHazardRemoteDataSource();
    });

/// Throttled nearby-hazard RPC fetch + Hive cache + upward sync.
final Provider<RoadHazardSyncService> roadHazardSyncServiceProvider =
    Provider<RoadHazardSyncService>((Ref ref) {
      return RoadHazardSyncService(
        repository: ref.watch(roadHazardRepositoryProvider),
        remote: ref.watch(roadHazardRemoteDataSourceProvider),
      );
    });

/// Headless OpenStreetMap / Overpass road enricher (silent offline fallback).
final Provider<OsmRoadEnricherService> osmRoadEnricherServiceProvider =
    Provider<OsmRoadEnricherService>((Ref ref) {
      final OsmRoadEnricherService service = OsmRoadEnricherService(
        repository: ref.watch(roadHazardRepositoryProvider),
      );
      ref.onDispose(() => unawaited(service.dispose()));
      return service;
    });

/// Self-learning Z-axis speed-bump detector over the shared accelerometer.
final Provider<SpeedBumpDetector> speedBumpDetectorProvider =
    Provider<SpeedBumpDetector>((Ref ref) {
      final LiveTelemetryEngine telemetry = ref.watch(
        liveTelemetryEngineProvider,
      );
      final RoadHazardSyncService sync = ref.watch(roadHazardSyncServiceProvider);
      return SpeedBumpDetector(
        repository: ref.watch(roadHazardRepositoryProvider),
        speedKmhProvider: () => telemetry.state.smoothedSpeedKmh,
        positionProvider: () {
          final double? latitude = telemetry.state.latitude;
          final double? longitude = telemetry.state.longitude;
          if (latitude == null || longitude == null) return null;
          return (latitude: latitude, longitude: longitude);
        },
        onDetected: (RoadHazard hazard) {
          unawaited(sync.syncDetectedHazard(hazard));
        },
      );
    });

/// Forward look-ahead hazard, saved-place radar and fatigue engine.
final Provider<RoadAwarenessEngine> roadAwarenessEngineProvider =
    Provider<RoadAwarenessEngine>((Ref ref) {
      final PlaceLocalDataSource places = ref.watch(
        placeLocalDataSourceProvider,
      );
      final RoadAwarenessEngine engine = RoadAwarenessEngine(
        repository: ref.watch(roadHazardRepositoryProvider),
        enricher: ref.watch(osmRoadEnricherServiceProvider),
        savedPlaces: places.getAllSync,
        onChime: () {
          try {
            unawaited(
              SystemSound.play(
                SystemSoundType.click,
              ).catchError((Object _) {}),
            );
          } catch (_) {
            // Best-effort gentle chime; never interrupt audio or the UI.
          }
        },
      );
      ref.onDispose(() => unawaited(engine.dispose()));
      return engine;
    });

/// Riverpod mirror of [RoadAwarenessEngine.state].
class RoadAwarenessNotifier extends Notifier<RoadAwarenessState> {
  @override
  RoadAwarenessState build() {
    if (!ref.watch(automotionAvailableProvider)) {
      return const RoadAwarenessState();
    }
    final RoadAwarenessEngine engine = ref.watch(roadAwarenessEngineProvider);
    final Locale? locale = ref.watch(localeControllerProvider);
    final String languageCode =
        locale?.languageCode ?? PlatformDispatcher.instance.locale.languageCode;
    engine.setLanguageCode(languageCode);

    final StreamSubscription<RoadAwarenessState> states = engine.changes.listen(
      (RoadAwarenessState next) {
        if (ref.mounted) state = next;
      },
    );
    ref.onDispose(states.cancel);

    final LiveTelemetryEngine telemetry = ref.watch(
      liveTelemetryEngineProvider,
    );
    final RoadHazardSyncService hazardSync = ref.watch(
      roadHazardSyncServiceProvider,
    );
    unawaited(hazardSync.syncPendingUpward());
    final StreamSubscription<LiveTelemetryState> fixes = telemetry.changes
        .listen((LiveTelemetryState fix) {
          final double? latitude = fix.latitude;
          final double? longitude = fix.longitude;
          if (latitude == null || longitude == null) return;
          engine.observeFix(
            latitude: latitude,
            longitude: longitude,
            speedKmh: fix.smoothedSpeedKmh,
            headingDeg: fix.headingDeg,
            timestamp: fix.lastFixAt ?? DateTime.now(),
          );
          unawaited(
            hazardSync.maybeFetchNearby(
              latitude: latitude,
              longitude: longitude,
            ),
          );
        });
    ref.onDispose(fixes.cancel);

    final MotionSensorHub hub = ref.watch(motionSensorHubProvider);
    final SpeedBumpDetector detector = ref.watch(speedBumpDetectorProvider);
    final StreamSubscription<AccelerometerSample> accelerometer = hub
        .accelerometer
        .listen(detector.observeSample);
    ref.onDispose(accelerometer.cancel);
    final StreamSubscription<GyroscopeSample> gyroscope = hub.gyroscope.listen(
      engine.observeGyroscope,
    );
    ref.onDispose(gyroscope.cancel);

    return engine.state;
  }
}

final NotifierProvider<RoadAwarenessNotifier, RoadAwarenessState>
roadAwarenessProvider =
    NotifierProvider<RoadAwarenessNotifier, RoadAwarenessState>(
      RoadAwarenessNotifier.new,
    );

/// Phase-2 reactive telemetry engine (single instance per app session).
final Provider<LiveTelemetryEngine> liveTelemetryEngineProvider =
    Provider<LiveTelemetryEngine>((Ref ref) {
      final LiveTelemetryEngine engine = LiveTelemetryEngine(
        store: ref.watch(parkedCarStoreProvider),
      );
      unawaited(engine.restore());
      ref.onDispose(engine.dispose);
      return engine;
    });

/// Bridges [LiveTelemetryEngine] into a Riverpod-readable snapshot for the
/// dashboard and the upcoming Landscape Driver Cockpit.
class LiveTelemetryNotifier extends Notifier<LiveTelemetryState> {
  @override
  LiveTelemetryState build() {
    final LiveTelemetryEngine engine = ref.watch(liveTelemetryEngineProvider);
    final StreamSubscription<LiveTelemetryState> subscription = engine.changes
        .listen((LiveTelemetryState next) {
          if (ref.mounted) state = next;
        });
    ref.onDispose(subscription.cancel);
    return engine.state;
  }
}

final NotifierProvider<LiveTelemetryNotifier, LiveTelemetryState>
liveTelemetryProvider =
    NotifierProvider<LiveTelemetryNotifier, LiveTelemetryState>(
      LiveTelemetryNotifier.new,
    );

/// Phase-1 AutoMotion tracker (distance + max speed while the app is open).
final Provider<AutoMotionService> autoMotionServiceProvider =
    Provider<AutoMotionService>((Ref ref) {
      // Resolved once, here: the hint closure may fire long after this build,
      // and a `ref.read` from inside it would touch a possibly-disposed Ref.
      final TransportClassifier classifier = ref.watch(
        transportClassifierProvider,
      );
      // Resolved here (not lazily inside the predicate) so the closure never
      // touches a disposed Ref: the foreground service is shared with this
      // tracker, and stopping AutoMotion must leave it up while it records.
      final GpsTrackerService gps = ref.watch(gpsTrackerProvider);
      return AutoMotionService(
        dailyStore: ref.watch(autoMotionDataSourceProvider),
        motion: ref.watch(motionSignalProvider),
        gapRecovery: ref.watch(gapRecoveryServiceProvider),
        deadReckoning: ref.watch(deadReckoningServiceProvider),
        behavior: ref.watch(motionBehaviorAnalyzerProvider),
        fused: ref.watch(fusedLocationServiceProvider),
        hub: ref.watch(locationHubProvider),
        telemetry: ref.watch(liveTelemetryEngineProvider),
        stationaryDetector: ref.watch(stationaryIdleDetectorProvider),
        // The pedometer: drained once per accepted fix, so every recorded
        // point carries the steps since the previous one.
        stepCounter: ref.watch(stepCounterServiceProvider),
        // The Android foreground service is started and stopped by the
        // tracker itself, so AutoMotion records in the background even when a
        // caller starts it without going through the widget controller.
        foreground: ref.watch(foregroundTrackingServiceProvider),
        otherTrackerRecording: () => gps.isTracking,
        // Stamps each recorded fix with the shared sensor verdict so
        // classification can recognise a car crawling at walking speed.
        activityHint: () => _activityHintOf(classifier.mode),
      );
    });

/// The persisted `detectedActivity` label for a sensor verdict.
///
/// A train rides like a vehicle for classification purposes: both are
/// "not on foot", and the timeline only distinguishes drive / walk / stop.
String _activityHintOf(TransportMode mode) {
  switch (mode) {
    case TransportMode.vehicle:
    case TransportMode.train:
      return TrackPoint.inVehicle;
    case TransportMode.walking:
      return TrackPoint.walking;
    case TransportMode.stationary:
      return TrackPoint.still;
  }
}

/// Android foreground service + runtime permissions that keep the daily
/// trackers alive while MapNote is backgrounded.
final Provider<ForegroundTrackingService> foregroundTrackingServiceProvider =
    Provider<ForegroundTrackingService>(
      (Ref ref) => ForegroundTrackingService(),
    );

/// Sensor-driven sampling stack: the shared accelerometer feed, the transport
/// classifier whose verdicts drive the adaptive sampling profile, the
/// dead-reckoning engine and the slow battery poll.
///
/// Exactly one instance runs while **either** daily tracker records (the same
/// rule the foreground service follows), so a stationary phone never keeps the
/// accelerometer hardware or a 1 s GPS request alive merely because a toggle
/// is on: the classifier's "stationary" verdict stretches the interval to
/// 60 s behind a 50 m movement filter. The driving-behavior analyzer is
/// deliberately *not* part of this stack — its lifecycle stays owned by
/// `AutoMotionController`, because its events surface on the AutoMotion
/// dashboard.
class AdaptiveTrackingStack {
  bool _running = false;
  StreamSubscription<TransportMode>? _modes;
  StreamSubscription<double>? _residuals;

  /// Whether the stack is currently running (diagnostics/tests).
  bool get isRunning => _running;

  /// Brings the stack in line with [needed]: starts it when needed and down,
  /// stops it when it is running and no longer needed. Idempotent, so both
  /// tracker controllers can fire it after every start/stop — a call that
  /// finds the desired state already reached does nothing.
  Future<void> sync({
    required bool needed,
    required MotionSensorHub hub,
    required TransportClassifier classifier,
    required DeadReckoningService deadReckoning,
    required AdaptiveSamplingNotifier sampling,
    required StationaryIdleDetector idleDetector,
  }) async {
    if (needed == _running) return;
    _running = needed;
    if (needed) {
      // Hub first: the classifier and dead reckoning listen to its fan-out,
      // which buffers nothing while unlistened.
      await hub.start();
      await classifier.start();
      await deadReckoning.start();
      // Classifier verdicts drive the shared profile (battery arrives through
      // the poll); a disposed stack stops consuming them.
      _modes = classifier.modes.listen(sampling.observeTransport);
      // The idle detector consumes the gravity-free residual of every analysis
      // window: once the position stream is closed for a parked device, the
      // accelerometer is the only witness left that can wake it up again.
      _residuals = classifier.residualStream.listen(
        idleDetector.observeAcceleration,
      );
      sampling.startPolling();
      return;
    }
    await _modes?.cancel();
    _modes = null;
    await _residuals?.cancel();
    _residuals = null;
    await classifier.stop();
    await deadReckoning.stop();
    sampling.stopPolling();
    await hub.stop();
    // No tracker is running any more, so "idle" no longer means anything.
    idleDetector.reset();
  }

  /// Tears down the subscription without touching the (provider-scoped)
  /// services themselves — used when the provider is disposed.
  void cancel() {
    _running = false;
    unawaited(_modes?.cancel());
    _modes = null;
    unawaited(_residuals?.cancel());
    _residuals = null;
  }
}

/// The shared sensor-driven sampling stack (see [AdaptiveTrackingStack]).
final Provider<AdaptiveTrackingStack> adaptiveTrackingStackProvider =
    Provider<AdaptiveTrackingStack>((Ref ref) {
      final AdaptiveTrackingStack stack = AdaptiveTrackingStack();
      ref.onDispose(stack.cancel);
      return stack;
    });

final Provider<NavigationService> navigationServiceProvider =
    Provider<NavigationService>((Ref ref) {
      // Rebuilt whenever the preferred-app setting changes, so every
      // `nav.navigate(...)` call site picks the new app automatically.
      return NavigationService(
        preferredApp: ref.watch(preferredNavAppProvider),
      );
    });

final Provider<ShareIntentService> shareIntentServiceProvider =
    Provider<ShareIntentService>((Ref ref) => const ShareIntentService());

/// Dials / messages a station manager from the place-detail screen.
final Provider<ManagerContactService> managerContactServiceProvider =
    Provider<ManagerContactService>((Ref ref) => const ManagerContactService());

/// Spots raw Plus Codes in the clipboard so the app can offer a one-tap import.
final Provider<SmartClipboardService> smartClipboardServiceProvider =
    Provider<SmartClipboardService>((Ref ref) => const SmartClipboardService());

/// Reverse/forward geocoding used to suggest a name and notes for a location.
///
/// Constructed lazily and best-effort: [GeocodingService] never touches the
/// platform geocoder until it is asked to, and returns `null` offline.
/// When cloud AI is enabled and a Geoapify key is configured, attempts Geoapify
/// reverse geocoding first, then falls back to the native geocoder automatically.
final Provider<GeocodingService> geocodingServiceProvider =
    Provider<GeocodingService>(
      (Ref ref) => GeocodingService(
        isCloudEnabled: ref.watch(cloudGeocodingEnabledProvider),
        geoApifyClient: ref.watch(geoApifyClientProvider),
      ),
    );

final Provider<BiometricService> biometricServiceProvider =
    Provider<BiometricService>((Ref ref) => const BiometricService());

final Provider<HomeShortcutService> homeShortcutServiceProvider =
    Provider<HomeShortcutService>((Ref ref) {
      final HomeShortcutService service = HomeShortcutService();
      ref.onDispose(service.dispose);
      return service;
    });

/// Keeps the launcher icon's light/dark variant in sync with the theme.
final Provider<DynamicIconService> dynamicIconServiceProvider =
    Provider<DynamicIconService>((Ref ref) => const DynamicIconService());

final Provider<AuthService> authServiceProvider = Provider<AuthService>(
  (Ref ref) => GoogleAuthService(),
);

/// UI-free Supabase token refresh used when the app returns to the foreground.
final Provider<SessionRefreshService> sessionRefreshServiceProvider =
    Provider<SessionRefreshService>(
      (Ref ref) => const SessionRefreshService(),
    );

final Provider<DriveService> driveServiceProvider = Provider<DriveService>((
  Ref ref,
) {
  return GoogleDriveService(ref.watch(authServiceProvider));
});

final Provider<SyncRepository> syncRepositoryProvider =
    Provider<SyncRepository>((Ref ref) {
      return SyncRepository(
        placeRepository: ref.watch(placeRepositoryProvider),
        driveService: ref.watch(driveServiceProvider),
        settingsRepository: ref.watch(settingsRepositoryProvider),
        authService: ref.watch(authServiceProvider),
      );
    });

final Provider<BackgroundSyncScheduler> backgroundSyncSchedulerProvider =
    Provider<BackgroundSyncScheduler>(
      (Ref ref) => const BackgroundSyncScheduler(),
    );

// ---------------------------------------------------------------------------
// Monitoring & recommendation agent
// ---------------------------------------------------------------------------

/// Local, privacy-safe event/health log (lifecycle, sync, parse, latency).
final Provider<AppHealthLogger> appHealthLoggerProvider =
    Provider<AppHealthLogger>((Ref ref) {
      return AppHealthLogger(
        ref.watch(hiveDatabaseProvider).settingsBox,
      );
    });

/// Sanitized issue-reporting facade layered over the health log.
final Provider<AppObserverService> appObserverServiceProvider =
    Provider<AppObserverService>((Ref ref) {
      return AppObserverService(ref.watch(appHealthLoggerProvider));
    });

// ---------------------------------------------------------------------------
// Adaptive engine: orchestrator, activity gate and adaptive memory
// ---------------------------------------------------------------------------

/// The central FSM coordinating every adaptive subsystem. Pure and cheap to
/// build; it holds no resources, so nothing needs disposing.
final Provider<AdaptiveEngineOrchestrator> adaptiveEngineOrchestratorProvider =
    Provider<AdaptiveEngineOrchestrator>(
      (Ref ref) => AdaptiveEngineOrchestrator(),
    );

/// The activity gate: still/walking vs a confirmed road vehicle.
///
/// Owns the only cheap always-on window judgement in the app, and is the single
/// authority on whether the expensive motion pipeline may run at all.
final Provider<ActivityStateManager> activityStateManagerProvider =
    Provider<ActivityStateManager>((Ref ref) {
      final ActivityStateManager manager = ActivityStateManager();
      ref.onDispose(manager.dispose);
      return manager;
    });

/// The gate in front of the analysis pipeline.
///
/// Its [MotionGate.gated] stream — not the raw hub — is what
/// [mlClassifierIsolateProvider] and [motionBehaviorAnalyzerProvider] consume,
/// so while the user is indoors nothing reaches them: no ring buffer, no
/// gravity EMA, no isolate request. That is the battery/thermal saving the
/// whole gate exists for.
final Provider<MotionGate> motionGateProvider = Provider<MotionGate>((Ref ref) {
  final MotionGate gate = MotionGate(
    manager: ref.watch(activityStateManagerProvider),
    hub: ref.watch(motionSensorHubProvider),
  );
  ref.onDispose(gate.dispose);
  return gate;
});

/// AES-256 key for the adaptive-profile box, kept in the platform keystore.
final Provider<AdaptiveProfileKeyStore> adaptiveProfileKeyStoreProvider =
    Provider<AdaptiveProfileKeyStore>(
      (Ref ref) =>
          const AdaptiveProfileKeyStore(read: _readSecret, write: _writeSecret),
    );

/// The learned per-device motion profile (vibration baselines, thresholds).
///
/// Holds only numbers — no user content — so it needs no biometric gate, and
/// every failure degrades to the documented defaults rather than disabling
/// classification.
final Provider<AdaptiveProfileRepository> adaptiveProfileRepositoryProvider =
    Provider<AdaptiveProfileRepository>((Ref ref) {
      final AdaptiveProfileRepository repository = AdaptiveProfileRepository(
        keyStore: ref.watch(adaptiveProfileKeyStoreProvider),
      );
      ref.onDispose(repository.close);
      return repository;
    });

/// Locally-observed app health: frame pacing, memory, background time.
///
/// Entirely offline — the snapshot only ever feeds the local health log.
final Provider<SelfDiagnosticMonitor> selfDiagnosticMonitorProvider =
    Provider<SelfDiagnosticMonitor>((Ref ref) {
      return SelfDiagnosticMonitor(readMemoryBytes: _readProcessMemory);
    });

/// Owns the authenticated session that keeps the encrypted vault unlocked.
///
/// The single place that decides when the vault must re-prompt: the device lock
/// screen, backgrounding past the grace period, inactivity past the timeout, or
/// an explicit end. Its stream is what the app root listens to in order to
/// actually lock the vault.
///
/// The timeout and the device-lock behaviour come from [SettingsRepository], so
/// the user's choice in Settings is honoured from the very first session. The
/// settings read is *best-effort*: a container without a Hive box (widget tests,
/// or a corrupt box) must still get a working guard with the safe defaults rather
/// than throwing, because the guard is on the vault's critical path.
final Provider<SessionGuard> sessionGuardProvider = Provider<SessionGuard>((
  Ref ref,
) {
  final SettingsRepository? settings = _tryReadSettings(ref);
  final SessionGuard guard = SessionGuard(
    tokenStore: ref.watch(sessionTokenStoreProvider),
    inactivityTimeout: Duration(
      minutes:
          settings?.sessionTimeoutMinutes ??
          SessionGuard.defaultInactivityTimeout.inMinutes,
    ),
    lockOnDeviceLock: settings?.isLockOnDeviceLockEnabled ?? true,
  );
  ref.onDispose(guard.dispose);
  return guard;
});

/// Reads [settingsRepositoryProvider], or `null` when it is unavailable.
///
/// Reading a provider that throws (no Hive box) would poison this provider's
/// state permanently in Riverpod, so the failure is contained here.
SettingsRepository? _tryReadSettings(Ref ref) {
  try {
    return ref.watch(settingsRepositoryProvider);
  } catch (_) {
    return null;
  }
}

/// How long the encrypted vault may stay unlocked without interaction, in
/// minutes, as chosen in Settings.
///
/// Changing it also applies it to the already-built [sessionGuardProvider] so the
/// new window takes effect on the next tick rather than on the next launch.
class SessionTimeoutController extends Notifier<int> {
  @override
  int build() => ref.watch(settingsRepositoryProvider).sessionTimeoutMinutes;

  Future<void> setMinutes(int minutes) async {
    await ref
        .read(settingsRepositoryProvider)
        .setSessionTimeoutMinutes(minutes);
    ref
        .read(sessionGuardProvider)
        .setInactivityTimeout(Duration(minutes: minutes));
    state = minutes;
  }
}

/// The user's choice of inactivity window (minutes).
final NotifierProvider<SessionTimeoutController, int> sessionTimeoutProvider =
    NotifierProvider<SessionTimeoutController, int>(
      SessionTimeoutController.new,
    );

/// Whether reaching the device lock screen ends the vault session immediately.
///
/// Changing it also updates the live [sessionGuardProvider] so the switch takes
/// effect without a restart.
class LockOnDeviceLockController extends Notifier<bool> {
  @override
  bool build() =>
      ref.watch(settingsRepositoryProvider).isLockOnDeviceLockEnabled;

  Future<void> setEnabled(bool value) async {
    await ref
        .read(settingsRepositoryProvider)
        .setLockOnDeviceLockEnabled(value);
    ref.read(sessionGuardProvider).setLockOnDeviceLock(value);
    state = value;
  }
}

/// Whether the vault locks the moment the device does.
final NotifierProvider<LockOnDeviceLockController, bool>
lockOnDeviceLockProvider = NotifierProvider<LockOnDeviceLockController, bool>(
  LockOnDeviceLockController.new,
);

/// Whether the biometric (encrypted) vault is offered.
///
/// Turning it off hides the encrypted-vault entry points and closes an open
/// vault session. It never deletes anything: places already moved into the
/// encrypted box stay encrypted on disk and reappear as soon as the vault is
/// switched back on, so the toggle can never lose a place.
class BiometricVaultEnabledController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).isBiometricVaultEnabled;

  Future<void> setEnabled(bool value) async {
    await ref.read(settingsRepositoryProvider).setBiometricVaultEnabled(value);
    state = value;
  }
}

/// Whether the biometric vault is available to the user.
final NotifierProvider<BiometricVaultEnabledController, bool>
biometricVaultEnabledProvider =
    NotifierProvider<BiometricVaultEnabledController, bool>(
      BiometricVaultEnabledController.new,
    );

/// Distinguishes a hand-held device from one lying still on a surface, from
/// accelerometer micro-movements.
///
/// Feeds the [SessionGuard]'s surface-idle verdict, which shortens the vault's
/// inactivity window when the phone has been abandoned on a table. The stream is
/// opened only when a session is worth protecting; a stopped detector leaves the
/// verdict `unknown`, which the guard treats as hand-held (the longer clock), so
/// a missing sensor can never lock a session early.
final Provider<DeviceLockDetector> deviceLockDetectorProvider =
    Provider<DeviceLockDetector>((Ref ref) {
      final DeviceLockDetector detector = DeviceLockDetector(
        hub: ref.watch(motionSensorHubProvider),
      );
      ref.onDispose(detector.dispose);
      return detector;
    });

/// The current hand-held / surface-idle verdict, as reactive state.
///
/// A stream over [DeviceLockDetector.contextChanges]: the detector publishes a
/// value only when the verdict actually changes, so this costs nothing between
/// transitions and needs no polling timer. The current value is emitted first,
/// so a screen that opens mid-stillness dims at once rather than waiting for the
/// next transition.
final StreamProvider<InteractionContext> interactionContextProvider =
    StreamProvider<InteractionContext>((Ref ref) {
      final DeviceLockDetector detector = ref.watch(deviceLockDetectorProvider);
      return _contextStream(detector);
    });

Stream<InteractionContext> _contextStream(DeviceLockDetector detector) async* {
  yield detector.context;
  yield* detector.contextChanges;
}

/// Platform-keystore-backed store for the opaque session token.
final Provider<SessionTokenStore> sessionTokenStoreProvider =
    Provider<SessionTokenStore>((Ref ref) => const SecureSessionTokenStore());

/// Reads a secret from the platform keystore (adapter for the profile key).
Future<String?> _readSecret(String key) =>
    const SecureSessionTokenStore().read(key);

/// Writes a secret to the platform keystore (adapter for the profile key).
Future<void> _writeSecret(String key, String value) =>
    const SecureSessionTokenStore().write(key, value);

/// Reads the process resident set size in bytes.
///
/// Returns 0 when `dart:io` has no answer (a platform without `/proc`, or a
/// test environment): the diagnostic monitor treats 0 as "unknown", and a
/// health metric must never be the reason something throws.
int _readProcessMemory() {
  try {
    return ProcessInfo.currentRss;
  } catch (_) {
    return 0;
  }
}

// ---------------------------------------------------------------------------
// Analytics
// ---------------------------------------------------------------------------

/// Firebase Analytics facade.
///
/// Analytics facade (privacy-safe, no-op by default after Firebase removal).
final Provider<AnalyticsService> analyticsServiceProvider =
    Provider<AnalyticsService>((Ref ref) => AnalyticsService());

/// Navigator observers for analytics. Empty after Firebase removal.
final Provider<List<NavigatorObserver>> analyticsNavigatorObserversProvider =
    Provider<List<NavigatorObserver>>((Ref ref) => const <NavigatorObserver>[]);

/// Pure, offline rule engine.
final Provider<LocalInsightEngine> localInsightEngineProvider =
    Provider<LocalInsightEngine>((Ref ref) => const LocalInsightEngine());

/// Build-time Gemini API-key pool with cooldown-based rotation.

/// Build-time Gemini API-key pool with cooldown-based rotation.
///
/// Empty when no key was compiled in, which keeps the cloud agent disabled.
final Provider<KeyRotationService> keyRotationServiceProvider =
    Provider<KeyRotationService>(
      (Ref ref) => KeyRotationService(keys: AppConfig.geminiApiKeys),
    );

/// Optional Gemini client (only active when an API key is configured).
final Provider<GeminiClient> geminiClientProvider = Provider<GeminiClient>((
  Ref ref,
) {
  final GeminiClient client = GeminiClient(
    keyRotation: ref.watch(keyRotationServiceProvider),
  );
  ref.onDispose(client.close);
  return client;
});

/// Optional Geoapify client (only active when an API key is configured AND
/// cloud AI is enabled in Settings). Falls back to native [package:geocoding].
final Provider<GeoapifyClient> geoApifyClientProvider =
    Provider<GeoapifyClient>((Ref ref) {
      final bool geocodingEnabled = ref.watch(cloudGeocodingEnabledProvider);
      final String geoApiKey = AppConfig.geoApiKey;

      if (!geocodingEnabled || geoApiKey.isEmpty) {
        // Return a client that immediately reports unconfigured.
        // The caller checks `isConfigured` before making requests.
        return GeoapifyClient(apiKey: '');
      }

      final GeoapifyClient client = GeoapifyClient(apiKey: geoApiKey);
      ref.onDispose(client.close);
      return client;
    });

/// Facade combining the local engine with the optional cloud client.
final Provider<AgentService> agentServiceProvider = Provider<AgentService>((
  Ref ref,
) {
  return AgentService(
    logger: ref.watch(appHealthLoggerProvider),
    settings: ref.watch(settingsRepositoryProvider),
    engine: ref.watch(localInsightEngineProvider),
    cloudClient: ref.watch(geminiClientProvider),
  );
});

// ---------------------------------------------------------------------------
// State
// ---------------------------------------------------------------------------

/// The list of saved places.
final AsyncNotifierProvider<PlacesNotifier, List<Place>> placesProvider =
    AsyncNotifierProvider<PlacesNotifier, List<Place>>(PlacesNotifier.new);

/// Authentication + account state.
final AsyncNotifierProvider<AuthNotifier, AuthUser?> authProvider =
    AsyncNotifierProvider<AuthNotifier, AuthUser?>(AuthNotifier.new);

/// Normalised auth session state for the privacy gate.
final Provider<AuthSessionState> authSessionStateProvider =
    Provider<AuthSessionState>((Ref ref) {
      final AuthUser? user = ref.watch(authProvider).value;
      return user == null
          ? AuthSessionState.signedOut
          : AuthSessionState.authenticated;
    });

/// The enforced privacy gateway for place reads.
///
/// Every feature that surfaces places (search, shortcuts, agent insights)
/// must obtain them through this gateway; locked places are masked
/// automatically.
final Provider<SafePlacesGateway> safePlacesGatewayProvider =
    Provider<SafePlacesGateway>((Ref ref) => SafePlacesGatewayImpl(
      vaultRepository: ref.watch(vaultRepositoryProvider),
      lockDetector: ref.watch(deviceLockDetectorProvider),
      authState: ref.watch(authSessionStateProvider),
    ));

/// Live location availability (GPS on/off + permission) for status indicators.
final AsyncNotifierProvider<LocationStatusNotifier, LocationStatus>
locationStatusProvider =
    AsyncNotifierProvider<LocationStatusNotifier, LocationStatus>(
      LocationStatusNotifier.new,
    );

/// Backup / sync status.
final NotifierProvider<SyncController, SyncState> syncControllerProvider =
    NotifierProvider<SyncController, SyncState>(SyncController.new);

/// Selected locale (null = follow the system language).
final NotifierProvider<LocaleController, Locale?> localeControllerProvider =
    NotifierProvider<LocaleController, Locale?>(LocaleController.new);

/// Automatic Circadian & Solar-Adaptive theme state.
///
/// Derived from the sun's elevation at the latest known coordinates (falling
/// back to Cairo) and re-evaluated every minute, plus immediately when a new
/// position arrives or a tunnel GPS blackout begins/ends. Manual
/// Light/Dark/System selection no longer exists.
final NotifierProvider<SolarThemeController, SolarThemeState>
solarThemeProvider = NotifierProvider<SolarThemeController, SolarThemeState>(
  SolarThemeController.new,
);

/// The active palette mode only. Widgets that just need the palette (including
/// the root `MaterialApp` and launcher-icon sync) watch this so the
/// minute-by-minute elevation refresh does not rebuild the app.
final Provider<SolarThemeMode> solarThemeModeProvider =
    Provider<SolarThemeMode>(
      (Ref ref) => ref.watch(
        solarThemeProvider.select(
          (SolarThemeState state) => state.mode,
        ),
      ),
    );

/// Clock used by the solar theme engine. Overridable in tests.
final Provider<DateTime Function()> solarClockProvider =
    Provider<DateTime Function()>((Ref ref) => DateTime.now);

/// Font scale preset, persisted.
final NotifierProvider<FontScaleController, FontScalePreset> fontScaleProvider =
    NotifierProvider<FontScaleController, FontScalePreset>(
      FontScaleController.new,
    );

/// Smart Insights produced by the monitoring & recommendation agent.
final AsyncNotifierProvider<AgentNotifier, List<AgentInsight>> agentProvider =
    AsyncNotifierProvider<AgentNotifier, List<AgentInsight>>(AgentNotifier.new);

/// Whether optional cloud (Gemini) suggestions are enabled.
final NotifierProvider<CloudAiController, bool> cloudAiEnabledProvider =
    NotifierProvider<CloudAiController, bool>(CloudAiController.new);

/// Whether optional Geoapify reverse geocoding may send a coordinate off-device.
///
/// Deliberately separate from [cloudAiEnabledProvider]: consent is per third
/// party, and both default to off.
final NotifierProvider<CloudGeocodingController, bool>
cloudGeocodingEnabledProvider =
    NotifierProvider<CloudGeocodingController, bool>(
      CloudGeocodingController.new,
    );

/// The app used to launch turn-by-turn navigation from place cards.
final NotifierProvider<PreferredNavAppController, PreferredNavApp>
preferredNavAppProvider =
    NotifierProvider<PreferredNavAppController, PreferredNavApp>(
      PreferredNavAppController.new,
    );

/// Whether the Smart Insights feature is shown on the Home screen.
final NotifierProvider<SmartInsightsController, bool>
smartInsightsEnabledProvider = NotifierProvider<SmartInsightsController, bool>(
  SmartInsightsController.new,
);
final NotifierProvider<GpsTrackingEnabledController, bool>
gpsTrackingEnabledProvider =
    NotifierProvider<GpsTrackingEnabledController, bool>(
      GpsTrackingEnabledController.new,
    );

/// Live daily distance/speed summary surfaced by the Settings tile.
final NotifierProvider<GpsTrackingController, GpsTrackingState>
gpsTrackingControllerProvider =
    NotifierProvider<GpsTrackingController, GpsTrackingState>(
      GpsTrackingController.new,
    );

/// Whether AutoMotion is enabled (Settings → AutoMotion).
final NotifierProvider<AutoMotionEnabledController, bool>
autoMotionEnabledProvider = NotifierProvider<AutoMotionEnabledController, bool>(
  AutoMotionEnabledController.new,
);

/// Live AutoMotion dashboard state surfaced by the Home card.
final NotifierProvider<AutoMotionController, AutoMotionState>
autoMotionControllerProvider =
    NotifierProvider<AutoMotionController, AutoMotionState>(
      AutoMotionController.new,
    );

/// AutoMotion's recorded days, newest-first, for the dashboard trip history.
final NotifierProvider<AutoMotionHistoryController, List<DailyGpsSummary>>
autoMotionHistoryProvider =
    NotifierProvider<AutoMotionHistoryController, List<DailyGpsSummary>>(
      AutoMotionHistoryController.new,
    );

/// Serialized lifecycle queue for [GpsTrackingController]. Held in a provider
/// (not a controller field) so the chain survives the controller being rebuilt
/// every time the toggle flips.
final Provider<_LifecycleQueue> _gpsLifecycleQueueProvider =
    Provider<_LifecycleQueue>((Ref ref) => _LifecycleQueue());

/// Serialized lifecycle queue for [AutoMotionController].
final Provider<_LifecycleQueue> _autoMotionLifecycleQueueProvider =
    Provider<_LifecycleQueue>((Ref ref) => _LifecycleQueue());

/// Serializes asynchronous tracker lifecycle calls.
///
/// `start()` and `stop()` both mutate the *single shared* tracker instance, so
/// they must never overlap: a `stop()` that runs concurrently with the
/// `start()` that follows it tears the freshly-attached position stream back
/// down, leaving the stream detached while the tracker still reports `true`.
/// That is the "stuck at 0.00 km" failure. Chaining every call onto one future
/// makes the interleave impossible — each action runs strictly after the one
/// before it has fully settled.
class _LifecycleQueue {
  Future<void> _tail = Future<void>.value();

  /// Runs [action] once every previously queued action has settled. The
  /// returned future completes (or errors) with [action] alone, so callers can
  /// still await their own result.
  Future<void> add(Future<void> Function() action) {
    final Future<void> next = _tail.then((_) => action());
    // Keep the chain alive when an action throws: a failed start/stop must not
    // stall every later toggle.
    _tail = next.catchError((Object _) {});
    return next;
  }
}

// ---------------------------------------------------------------------------
// Notifiers
// ---------------------------------------------------------------------------

class PlacesNotifier extends AsyncNotifier<List<Place>> {
  @override
  Future<List<Place>> build() => ref.watch(placeRepositoryProvider).getAll();

  Future<void> save(Place place) async {
    await ref.read(placeRepositoryProvider).saveLocalEdit(place);
    ref.read(appHealthLoggerProvider).log(HealthEventType.placeSaved);
    // Single funnel for every add/edit save path: no names, notes or
    // coordinates are sent (see AnalyticsService's privacy note).
    unawaited(
      ref.read(analyticsServiceProvider).logEvent(AnalyticsEvents.placeSaved),
    );
    await _refresh();
  }

  Future<void> delete(String id) async {
    await ref.read(placeRepositoryProvider).delete(id);
    ref.read(appHealthLoggerProvider).log(HealthEventType.placeDeleted);
    await _refresh();
  }

  /// Toggles a place's "pinned to top" flag.
  Future<void> setPinned(String id, bool pinned) =>
      _mutate(id, (Place place) => place.copyWith(isPinned: pinned));

  /// Moves a place into (or out of) the Hidden Vault.
  Future<void> setHidden(String id, bool hidden) =>
      _mutate(id, (Place place) => place.copyWith(isHidden: hidden));

  /// Locks or unlocks a place (biometric-gated navigation/editing).
  Future<void> setLocked(String id, bool locked) =>
      _mutate(id, (Place place) => place.copyWith(isLocked: locked));

  /// Pins the place's category (or resets it to auto when [locked] is false).
  ///
  /// Passing `locked: false` hands classification back to
  /// `ScientificInsightEngine.classifyPlace`, which the local data source runs
  /// on the next save.
  Future<void> setCategory(
    String id,
    PlaceCategory category, {
    required bool locked,
  }) => _mutate(
    id,
    (Place place) =>
        place.copyWith(category: category, isCategoryLocked: locked),
  );

  /// Stores the optional 1-Tap Vibe signal, or clears it when [vibe] is null.
  Future<void> setVibe(String id, PlaceVibe? vibe) => _mutate(
    id,
    (Place place) => place.copyWith(clearVibe: vibe == null, vibe: vibe),
  );

  Future<void> _mutate(String id, Place Function(Place) transform) async {
    final PlaceRepository repository = ref.read(placeRepositoryProvider);
    final Place? place = await repository.getById(id);
    if (place == null) return;
    await repository.saveLocalEdit(transform(place));
    await _refresh();
  }

  /// Re-fetches after a Drive restore triggered elsewhere.
  Future<void> reload() async {
    state = const AsyncValue<List<Place>>.loading();
    state = await AsyncValue.guard<List<Place>>(
      () => ref.read(placeRepositoryProvider).getAll(),
    );
  }

  Future<void> _refresh() async {
    final List<Place> places = await ref.read(placeRepositoryProvider).getAll();
    state = AsyncValue<List<Place>>.data(places);
  }
}

class AuthNotifier extends AsyncNotifier<AuthUser?> {
  /// Guards the silent restore against re-entering itself.
  ///
  /// **Process-wide on purpose.** `AuthNotifier` is recreated whenever the
  /// provider is rebuilt (theme, locale, a `ref.watch` upstream), and an
  /// instance field would reset with it. The restore must be single-flight
  /// across those rebuilds: on Android
  /// `GoogleSignIn.instance.attemptLightweightAuthentication()` routes through
  /// Credential Manager, which is allowed to show its chooser UI. That chooser
  /// is an Activity *in MapNote's own task*, so opening it backgrounds MapNote
  /// and dismissing it foregrounds MapNote again — a rebuild that re-enters the
  /// restore would launch the chooser again, forever. Exactly one attempt per
  /// process is therefore the rule (AGENT_SKILLS §2.1: restore is silent and
  /// never prompts).
  static bool _restoreAttempted = false;

  @override
  FutureOr<AuthUser?> build() {
    // Render the locally cached session synchronously so the first frame is the
    // Home screen, never a "Signing in..." loader. The silent sign-in below
    // then refreshes/validates the session in the background.
    final AuthUser? cached = _cachedUser(ref.read(settingsRepositoryProvider));

    // Only a device that *had* a session should ever try to restore one.
    // Attempting it signed-out is what summons the Credential Manager chooser:
    // there is no stored account to restore, so the platform offers to create
    // one. A signed-out launch must stay completely silent.
    if (cached != null && !_restoreAttempted) {
      final SettingsRepository settings = ref.read(settingsRepositoryProvider);
      if (_sessionIsTrusted(settings)) {
        // The cached session was demonstrably working recently (a Drive upload
        // or restore succeeded inside `sessionTrustWindow`), so there is
        // nothing to recover. Skipping the platform call is what keeps launch
        // silent on devices with several Google accounts, where the Credential
        // Manager chooser would otherwise take focus on every cold start.
        return cached;
      }
      _restoreAttempted = true;
      // Kick off the silent validation without blocking the initial build.
      unawaited(_signInSilentlyInBackground());
    }
    return cached;
  }

  /// Whether the cached session is fresh enough to skip the platform restore.
  ///
  /// `last_synced` is written *only* after a Drive upload or restore actually
  /// succeeded, both of which require a live bearer token. A recent value is
  /// therefore real evidence that the stored credentials still work, rather
  /// than an optimistic assumption. A missing or unparseable value is treated
  /// as "not trusted" so the restore still runs.
  bool _sessionIsTrusted(SettingsRepository settings) {
    final DateTime? lastSynced = settings.lastSynced;
    if (lastSynced == null) return false;
    final Duration age = DateTime.now().toUtc().difference(lastSynced);
    // A clock that jumped backwards yields a negative age; treat a future
    // timestamp as trustworthy rather than forcing a needless prompt.
    return age < AppConfig.sessionTrustWindow;
  }

  /// Re-arms the one-shot restore guard. For tests only.
  @visibleForTesting
  static void resetRestoreGuard() => _restoreAttempted = false;

  /// The user we persisted on the last successful sign-in, if any.
  AuthUser? _cachedUser(SettingsRepository settings) {
    final Map<String, dynamic>? raw = settings.authUser;
    if (raw == null) return null;
    final Object? id = raw['id'];
    final Object? email = raw['email'];
    if (id is! String || email is! String) return null;
    return AuthUser(
      id: id,
      email: email,
      displayName: raw['displayName'] as String?,
      photoUrl: raw['photoUrl'] as String?,
    );
  }

  /// Restores the Google session and validates the Drive token *after* the
  /// provider has already surfaced the cached session to the UI.
  ///
  /// Called at most once per process (see [_restoreAttempted]); the caller
  /// guarantees a cached session exists.
  Future<void> _signInSilentlyInBackground() async {
    final AuthService auth = ref.read(authServiceProvider);
    final SettingsRepository settings = ref.read(settingsRepositoryProvider);
    try {
      final AuthUser? user = await auth.signInSilently();
      if (!ref.mounted) return;

      if (user != null) {
        await _persist(user);
        if (!ref.mounted) return;
        state = AsyncValue<AuthUser?>.data(user);
      } else {
        // The platform had no restorable session. That is *not* proof the
        // account is gone: `attemptLightweightAuthentication` legitimately
        // returns null while a chooser is pending, when the device is
        // temporarily unavailable, or when the user dismissed it. Keep the
        // cached session so the UI stays signed in and the next explicit
        // sign-in can re-establish it — a transient refusal must never sign
        // the user out (AGENT_SKILLS §2.1: silent restore failure means
        // "stay as you are", not "clear the session").
        if (kDebugMode) {
          debugPrint(
            'MapNote: silent restore found no session; keeping cached state '
            '(logged in = ${settings.isLoggedIn})',
          );
        }
      }
    } catch (error, stackTrace) {
      // Offline or transient failure: keep the cached session so the UI stays
      // on the Home screen. Report a coarse, sanitized issue only when a real
      // session existed but could not be validated — otherwise a signed-out
      // user going offline would spam the log.
      if (settings.isLoggedIn) {
        AppLogger.log(
          category: 'AUTH',
          message: 'Silent sign-in restore failed',
          error: error,
          stackTrace: stackTrace,
        );
        ref
            .read(appObserverServiceProvider)
            .logIssue(
              category: AppIssueCategory.sync,
              error: error.toString(),
              stackTrace: stackTrace.toString(),
            );
      }
    }
  }

  Future<void> _persist(AuthUser user) async {
    await ref
        .read(settingsRepositoryProvider)
        .saveAuthSession(<String, dynamic>{
          'id': user.id,
          'email': user.email,
          'displayName': user.displayName,
          'photoUrl': user.photoUrl,
        });
  }

  /// Interactive Google sign-in.
  ///
  /// Errors are **re-thrown** after restoring the previous state. Two reasons:
  ///
  ///  * The caller (the Account screen) can only show a specific message if it
  ///    receives the exception; `AsyncValue.guard` used to swallow it into the
  ///    provider state, so the screen's `catch` never ran and the user just saw
  ///    the generic "Something went wrong" tile.
  ///  * Leaving the provider in an `AsyncError` state wedges the account card:
  ///    the error branch has no sign-in button, so a single transient failure
  ///    (a dismissed chooser, `DEVELOPER_ERROR`, no network) made sign-in
  ///    permanently unreachable until the app restarted.
  Future<void> signIn() async {
    final AuthUser? previous = state.value;
    state = const AsyncValue<AuthUser?>.loading();
    try {
      final AuthUser user = await ref.read(authServiceProvider).signIn();
      await _persist(user);
      state = AsyncValue<AuthUser?>.data(user);
    } catch (error, stackTrace) {
      // Fall back to whatever the user was before the attempt (usually
      // "signed out"), so the card renders its normal controls again.
      state = AsyncValue<AuthUser?>.data(previous);
      debugPrint('MapNote sign-in error: $error');
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> signOut() async {
    await ref.read(authServiceProvider).signOut();
    final SettingsRepository settings = ref.read(settingsRepositoryProvider);
    // This is the *only* place (besides Global Data Reset) that clears the
    // remembered device session. Local places and settings are untouched.
    await settings.saveAuthSession(null);
    // Strict gate: an explicit sign-out sends the user back to the welcome
    // screen instead of leaving an unauthenticated app open.
    await settings.setFirstLaunch(true);
    state = const AsyncValue<AuthUser?>.data(null);
    ref.read(launchStateProvider.notifier).showWelcome();
    ref.invalidate(persistedSessionProvider);
  }
}

enum SyncStatus { idle, syncing, success, error, skipped, conflict }

class SyncState {
  const SyncState({
    this.status = SyncStatus.idle,
    this.lastSynced,
    this.outcome,
    this.error,
    this.errorCode,
    this.conflicts = const <SyncConflict>[],
  });

  final SyncStatus status;
  final DateTime? lastSynced;
  final SyncOutcome? outcome;
  final String? error;

  /// Stable machine-readable error code (e.g. backup validation codes) used by
  /// the UI to pick localized, actionable recovery messaging.
  final String? errorCode;
  final List<SyncConflict> conflicts;

  bool get isSyncing => status == SyncStatus.syncing;
  bool get hasConflicts => conflicts.isNotEmpty;
  bool get isBackupValidationError => errorCode != null;

  SyncState copyWith({
    SyncStatus? status,
    DateTime? lastSynced,
    SyncOutcome? outcome,
    bool clearError = false,
    String? errorCode,
    List<SyncConflict>? conflicts,
  }) {
    return SyncState(
      status: status ?? this.status,
      lastSynced: lastSynced ?? this.lastSynced,
      outcome: outcome ?? this.outcome,
      error: clearError ? null : (error ?? this.error), // ignore: unnecessary_this
      errorCode: clearError
          ? null
          : (errorCode ??
              this.errorCode), // ignore: unnecessary_this
      conflicts: conflicts ?? this.conflicts,
    );
  }
}

class SyncController extends Notifier<SyncState> {
  @override
  SyncState build() {
    return SyncState(
      lastSynced: ref.watch(settingsRepositoryProvider).lastSynced,
    );
  }

  /// Performs a record-level merge sync, keeping the UI state in sync.
  ///
  /// [userInitiated] marks a sync the user explicitly asked for -- the Sync
  /// button, pull-to-refresh, a "Sync now" insight. Only those may
  /// re-establish the Google session, because the platform call behind it
  /// ([_ensureSessionForDrive]) is allowed to raise the Credential Manager
  /// chooser. An *automatic* sync (app resume, "sync on open") must never
  /// carry it, or the chooser comes back on every cold launch.
  Future<void> syncNow({bool userInitiated = false}) async {
    final AppHealthLogger health = ref.read(appHealthLoggerProvider);
    health.log(HealthEventType.syncStarted);
    state = state.copyWith(status: SyncStatus.syncing, clearError: true);
    try {
      if (userInitiated) await _ensureSessionForDrive();
      final SyncExecution execution = await ref
          .read(syncRepositoryProvider)
          .synchronize();
      final SyncOutcome outcome = execution.outcome;
      health.log(
        outcome == SyncOutcome.skippedNotSignedIn
            ? HealthEventType.syncSkipped
            : HealthEventType.syncSucceeded,
        data: <String, Object?>{'outcome': outcome.name},
      );
      state = SyncState(
        status: execution.hasConflicts
            ? SyncStatus.conflict
            : (outcome == SyncOutcome.skippedNotSignedIn
                  ? SyncStatus.skipped
                  : SyncStatus.success),
        outcome: outcome,
        conflicts: execution.merge?.conflicts ?? const <SyncConflict>[],
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    } catch (e) {
      health.log(HealthEventType.syncFailed, message: e.toString());
      AppLogger.log(
        category: 'SYNC',
        message: 'Drive backup sync failed',
        error: e,
      );
      state = SyncState(
        status: SyncStatus.error,
        error: e.toString(),
        errorCode: e is BackupValidationException ? e.code : null,
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    }
    // The restored list (if any) should refresh the UI.
    await ref.read(placesProvider.notifier).reload();
  }

  /// Re-establishes the in-memory Google account before a Drive operation.
  ///
  /// Launch deliberately skips `attemptLightweightAuthentication()` when the
  /// cached session is still fresh (see `AuthNotifier._sessionIsTrusted`),
  /// because that call is allowed to raise the Credential Manager chooser and
  /// would otherwise take focus on every cold start. Skipping it also means
  /// `AuthService.isSignedIn` is false until something restores the account —
  /// which would make `SyncRepository` report `skippedNotSignedIn`.
  ///
  /// So the restore happens here instead, on the first *explicit* Drive
  /// operation — the Sync or Restore button. That is the right place for it:
  /// the user has tapped something, so platform UI is expected and
  /// unremarkable, whereas UI appearing unbidden on launch is exactly what we
  /// set out to prevent. Cheap to call repeatedly — once the account is live
  /// this returns immediately.
  ///
  /// Only ever call this from a user-initiated path. An automatic sync (app
  /// resume, "sync on open") that called it would put the chooser straight
  /// back on the cold-launch path this method exists to protect.
  Future<void> _ensureSessionForDrive() async {
    final AuthService auth = ref.read(authServiceProvider);
    if (auth.isSignedIn) return;
    final SettingsRepository settings = ref.read(settingsRepositoryProvider);
    if (!settings.isLoggedIn) return; // Signed out: nothing to re-establish.
    try {
      await auth.signInSilently();
    } catch (error) {
      // Best-effort. The Drive call below will report the failure properly if
      // the session really could not be recovered.
      AppLogger.log(
        category: 'AUTH',
        message: 'On-demand session restore before Drive sync failed',
        error: error,
      );
    }
  }

  /// Silent sync for app lifecycle events (e.g. returning to the foreground).
  ///
  /// Skips when a sync is already running, and throttles to at most one sync
  /// per [silentSyncMinInterval] so quick app switches stay cheap and do not
  /// hammer the Drive API.
  ///
  /// Deliberately *not* user-initiated: this runs on every app resume, and
  /// re-establishing the session here would raise the Credential Manager
  /// chooser over the app the moment the user comes back to it.
  Future<void> syncSilently() async {
    if (state.isSyncing) return;
    final DateTime? lastSynced = state.lastSynced;
    if (lastSynced != null &&
        DateTime.now().toUtc().difference(lastSynced) < silentSyncMinInterval) {
      return;
    }
    await syncNow();
  }

  static const Duration silentSyncMinInterval = Duration(minutes: 1);

  /// Downloads and merges the Drive backup. Always user-initiated: the Restore
  /// button is the only caller, so platform UI is expected here.
  Future<void> restoreFromDrive() async {
    final AppHealthLogger health = ref.read(appHealthLoggerProvider);
    health.log(
      HealthEventType.syncStarted,
      data: <String, Object?>{'kind': 'restore'},
    );
    state = state.copyWith(status: SyncStatus.syncing, clearError: true);
    try {
      await _ensureSessionForDrive();
      final SyncExecution execution = await ref
          .read(syncRepositoryProvider)
          .restore();
      health.log(
        HealthEventType.syncSucceeded,
        data: <String, Object?>{'kind': 'restore'},
      );
      state = SyncState(
        status: execution.hasConflicts
            ? SyncStatus.conflict
            : SyncStatus.success,
        outcome: execution.hasConflicts
            ? SyncOutcome.conflictsDetected
            : SyncOutcome.restored,
        conflicts: execution.merge?.conflicts ?? const <SyncConflict>[],
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    } catch (e) {
      health.log(HealthEventType.syncFailed, message: e.toString());
      AppLogger.log(
        category: 'SYNC',
        message: 'Restore from Drive failed',
        error: e,
      );
      state = SyncState(
        status: SyncStatus.error,
        error: e.toString(),
        errorCode: e is BackupValidationException ? e.code : null,
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    }
    await ref.read(placesProvider.notifier).reload();
  }

  /// Imports a pasted `.mapnote` recovery payload. Fully offline; any conflicts
  /// are published through [SyncState] so the shared resolution UI can handle
  /// them exactly like a Drive conflict.
  Future<void> importRecoveryBackup(String raw) async {
    state = state.copyWith(status: SyncStatus.syncing, clearError: true);
    try {
      final SyncExecution execution = await ref
          .read(syncRepositoryProvider)
          .importRecoveryBackup(raw);
      state = SyncState(
        status: execution.hasConflicts
            ? SyncStatus.conflict
            : SyncStatus.success,
        outcome: execution.outcome,
        conflicts: execution.merge?.conflicts ?? const <SyncConflict>[],
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    } catch (e) {
      AppLogger.log(
        category: 'SYNC',
        message: 'Recovery import failed',
        error: e,
      );
      state = SyncState(
        status: SyncStatus.error,
        error: e.toString(),
        errorCode: e is BackupValidationException ? e.code : null,
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    }
    await ref.read(placesProvider.notifier).reload();
  }

  /// Applies one user decision (Keep local / Use cloud / Merge) and backs up
  /// the resulting record set. Only a user-initiated path may call this.
  Future<void> resolveConflict(
    SyncConflict conflict,
    SyncResolution choice,
  ) async {
    state = state.copyWith(status: SyncStatus.syncing, clearError: true);
    try {
      await _ensureSessionForDrive();
      final SyncExecution execution = await ref
          .read(syncRepositoryProvider)
          .resolveConflict(
            conflict,
            choice,
            resolve: (SyncConflict c, SyncResolution r) =>
                const SyncMerger().resolve(c, r),
          );
      state = SyncState(
        status: execution.hasConflicts
            ? SyncStatus.conflict
            : SyncStatus.success,
        outcome: execution.outcome,
        conflicts: execution.merge?.conflicts ?? const <SyncConflict>[],
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    } catch (e) {
      AppLogger.log(
        category: 'SYNC',
        message: 'Conflict resolution failed',
        error: e,
      );
      state = SyncState(
        status: SyncStatus.error,
        error: e.toString(),
        errorCode: e is BackupValidationException ? e.code : null,
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    }
    await ref.read(placesProvider.notifier).reload();
  }

  /// Recovery path for a corrupted/outdated cloud backup: explicitly replace the
  /// Drive file with a fresh backup from local data. User-initiated only.
  Future<void> replaceCloudBackupWithLocal() async {
    if (state.isSyncing) return;
    final AppHealthLogger health = ref.read(appHealthLoggerProvider);
    health.log(
      HealthEventType.syncStarted,
      data: <String, Object?>{'kind': 'replace_cloud_backup'},
    );
    state = state.copyWith(status: SyncStatus.syncing, clearError: true);
    try {
      await _ensureSessionForDrive();
      await ref.read(syncRepositoryProvider).backupToDrive();
      health.log(
        HealthEventType.syncSucceeded,
        data: <String, Object?>{'kind': 'replace_cloud_backup'},
      );
      state = SyncState(
        status: SyncStatus.success,
        outcome: SyncOutcome.uploaded,
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    } catch (e) {
      health.log(HealthEventType.syncFailed, message: e.toString());
      AppLogger.log(
        category: 'SYNC',
        message: 'Replace cloud backup failed',
        error: e,
      );
      state = SyncState(
        status: SyncStatus.error,
        error: e.toString(),
        errorCode: e is BackupValidationException ? e.code : null,
        lastSynced: ref.read(settingsRepositoryProvider).lastSynced,
      );
    }
  }
}

/// Runs the monitoring & recommendation agent.
///
/// [build] returns local, rule-based actionable alerts synchronously so no
/// spinner is ever shown, and a timer re-runs the agent periodically while the
/// app stays open. Passive suggestions (place tips, summaries, cloud LLM
/// ideas) are intentionally not surfaced: Smart Insights only shows status
/// alerts with a concrete fix.
class AgentNotifier extends AsyncNotifier<List<AgentInsight>> {
  Timer? _timer;

  @override
  Future<List<AgentInsight>> build() async {
    // Subscribe to the data the agent reasons about so it re-evaluates when
    // places, session, or tracking toggles change.
    ref.watch(placesProvider);
    ref.watch(settingsRepositoryProvider);
    ref.watch(authProvider);
    ref.watch(automotionAvailableProvider);
    ref.watch(autoMotionEnabledProvider);
    ref.watch(gpsTrackingEnabledProvider);
    ref.watch(todayMotionSnapshotProvider);

    _timer?.cancel();
    _timer = Timer(AppConfig.agentRefreshInterval, () {
      if (ref.mounted) ref.invalidateSelf();
    });
    ref.onDispose(() => _timer?.cancel());

    final AgentContext context = await _currentContext();
    return _visibleLocals(context);
  }

  /// Re-runs the agent immediately (used by the refresh button and on resume).
  Future<void> refresh() async {
    final AgentContext context = await _currentContext();
    state = AsyncValue<List<AgentInsight>>.data(_visibleLocals(context));
  }

  /// Persists a dismissal and removes the insight from the current list.
  Future<void> dismiss(String id) async {
    await ref.read(settingsRepositoryProvider).dismissInsight(id);
    final List<AgentInsight> current = state.value ?? const <AgentInsight>[];
    state = AsyncValue<List<AgentInsight>>.data(
      current.where((AgentInsight i) => i.id != id).toList(growable: false),
    );
  }

  Future<AgentContext> _currentContext() async {
    final List<Place> places = await _agentVisiblePlaces();
    final AuthUser? user = ref.read(authProvider).value;
    final SettingsRepository settings = ref.read(settingsRepositoryProvider);
    final bool automotionAvailable = ref.read(automotionAvailableProvider);
    final bool trackingPaused =
        automotionAvailable &&
        !ref.read(autoMotionEnabledProvider) &&
        !ref.read(gpsTrackingEnabledProvider);
    return AgentContext(
      places: places,
      health: ref.read(appHealthLoggerProvider).summary(),
      lastSynced: settings.lastSynced,
      isSignedIn: user != null,
      motion: ref.read(todayMotionSnapshotProvider),
      trackingPaused: trackingPaused,
    );
  }

  /// Places the agent may reason about.
  ///
  /// Locked places are masked content: the insight card renders place names
  /// and coordinates, so a locked place must not reach the engine until the
  /// [SafePlacesGateway] gate authorises it (its `getRawPlace` returns null
  /// while the vault is locked or the user is unauthenticated).
  Future<List<Place>> _agentVisiblePlaces() async {
    final List<Place> places =
        ref.read(placesProvider).value ?? const <Place>[];
    if (places.every((Place p) => !p.isLocked)) return places;
    final SafePlacesGateway gateway = ref.read(safePlacesGatewayProvider);
    final List<Place> visible = <Place>[];
    for (final Place p in places) {
      if (!p.isLocked) {
        visible.add(p);
        continue;
      }
      // Route the locked place through the gateway: it only comes back
      // while the vault gate authorises exposure.
      final Place? resolved = await gateway.getRawPlace(p.id);
      if (resolved != null) visible.add(resolved);
    }
    return visible;
  }

  List<AgentInsight> _visibleLocals(AgentContext context) {
    // Actionable status alerts reflect live state; they are never permanently
    // dismissed (an old dismissal must not hide e.g. an overdue backup).
    return ref
        .read(agentServiceProvider)
        .localInsights(context)
        .where((AgentInsight insight) => insight.isActionableAlert)
        .toList(growable: false);
  }
}

/// Persists the cloud-AI preference and nudges the agent to re-run.
class CloudAiController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).isCloudAiEnabled;

  Future<void> setEnabled(bool enabled) async {
    await ref.read(settingsRepositoryProvider).setCloudAiEnabled(enabled);
    state = enabled;
    await ref.read(agentProvider.notifier).refresh();
  }
}

/// Persists the Geoapify consent flag independently of Gemini consent.
class CloudGeocodingController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).isCloudGeocodingEnabled;

  Future<void> setEnabled(bool enabled) async {
    await ref
        .read(settingsRepositoryProvider)
        .setCloudGeocodingEnabled(enabled);
    state = enabled;
  }
}

/// Persists the preferred navigation app choice.
class PreferredNavAppController extends Notifier<PreferredNavApp> {
  @override
  PreferredNavApp build() =>
      ref.watch(settingsRepositoryProvider).preferredNavApp;

  Future<void> setPreferredApp(PreferredNavApp app) async {
    await ref.read(settingsRepositoryProvider).setPreferredNavApp(app);
    state = app;
  }
}

/// Which product flavour is running. Derived from the same platform-aware
/// [editionCapabilitiesProvider] the rest of the app reads, so the Admin
/// Approval card and the Smart Insights choice can never disagree with the
/// capability gate: Android is AutoMotion, Web/desktop is the build-defined
/// edition (Work unless a dart define opts in).
///
/// The enum itself is defined in `app_config.dart` (the single source of truth
/// for build-time edition capabilities); this provider only exposes it at
/// runtime so widgets that need edition-specific UI can read it. Tests that
/// exercise a specific edition override [editionCapabilitiesProvider].
final Provider<AppEdition> appEditionProvider = Provider<AppEdition>(
  (Ref ref) => ref.watch(editionCapabilitiesProvider).edition,
);

/// Persists the Smart Insights visibility toggle.
class SmartInsightsController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsRepositoryProvider).areSmartInsightsEnabled;

  Future<void> setEnabled(bool enabled) async {
    await ref.read(settingsRepositoryProvider).setSmartInsightsEnabled(enabled);
    state = enabled;
  }
}

class LocaleController extends Notifier<Locale?> {
  @override
  Locale? build() {
    final String? code = ref.watch(settingsRepositoryProvider).localeCode;
    if (code == null || code.isEmpty) return null;
    return Locale(code);
  }

  Future<void> setLocale(Locale? locale) async {
    await ref
        .read(settingsRepositoryProvider)
        .setLocaleCode(locale?.languageCode);
    state = locale;
  }
}

/// Keeps the automatic solar theme in step with the clock, the latest known
/// coordinates, Doppler speed and active tunnel GPS blackouts.
class SolarThemeController extends Notifier<SolarThemeState> {
  /// How often the sun elevation is re-evaluated while the app is alive.
  static const Duration refreshInterval = Duration(minutes: 1);

  double _latitude = SolarThemeEngine.fallbackLatitude;
  double _longitude = SolarThemeEngine.fallbackLongitude;
  double _speedKmh = 0;
  DateTime? _lastFixAt;
  bool _engineTunnel = false;
  Timer? _refreshTimer;
  Timer? _blackoutTimer;
  StreamSubscription<Position>? _positionsSub;
  StreamSubscription<EngineProfile>? _orchestratorSub;

  DateTime _now() => ref.read(solarClockProvider)();

  @override
  SolarThemeState build() {
    // Reuse the persisted live-area coordinate only if its box is already
    // open; the theme must never open Hive just to paint the first frame.
    if (Hive.isBoxOpen(LiveAreaTracker.boxName)) {
      final LiveAreaState? saved = LiveAreaState.fromMap(
        Hive.box<dynamic>(
          LiveAreaTracker.boxName,
        ).get(LiveAreaTracker.stateKey),
      );
      if (saved != null) {
        _latitude = saved.latitude;
        _longitude = saved.longitude;
      }
    }

    // Passive listener on the shared broadcast feed: the theme acquires no OS
    // location handle of its own, yet receives every fix any active tracker
    // publishes (coordinates and Doppler speed).
    _positionsSub = ref
        .read(locationHubProvider)
        .positions
        .listen(_onPosition);

    final AdaptiveEngineOrchestrator orchestrator = ref.read(
      adaptiveEngineOrchestratorProvider,
    );
    _engineTunnel = orchestrator.state == EngineState.tunnelDeadReckoning;
    _orchestratorSub = orchestrator.profiles.listen((EngineProfile profile) {
      if (!ref.mounted) return;
      final bool tunnel = profile.state == EngineState.tunnelDeadReckoning;
      if (tunnel == _engineTunnel) return;
      _engineTunnel = tunnel;
      _recompute();
    });

    // Cheap preference read (does not start tracking). Turning tracking off
    // clears any stale tunnel state so the theme cannot stick in night mode.
    ref.listen<bool>(autoMotionEnabledProvider, (bool? previous, bool next) {
      if (!ref.mounted || next) return;
      _clearTunnel();
    });

    // Seed from the OS last-known fix when no live stream is open yet. No
    // permission / no platform channel (widget tests) simply keeps the Cairo
    // fallback.
    unawaited(_loadLastKnownPosition());

    _refreshTimer = Timer.periodic(refreshInterval, (_) {
      if (!ref.mounted) return;
      _recompute();
    });

    ref.onDispose(() {
      _positionsSub?.cancel();
      _orchestratorSub?.cancel();
      _refreshTimer?.cancel();
      _blackoutTimer?.cancel();
    });

    return _evaluate();
  }

  /// Re-evaluates immediately (used when the app returns to the foreground).
  void refresh() {
    if (!ref.mounted) return;
    _recompute();
  }

  Future<void> _loadLastKnownPosition() async {
    try {
      final Position? position = await ref
          .read(locationServiceProvider)
          .lastKnownPosition();
      if (position == null || !ref.mounted) return;
      _applyCoordinates(position.latitude, position.longitude);
      _recompute();
    } catch (_) {
      // Permission denied or unsupported platform: keep the fallback.
    }
  }

  void _onPosition(Position position) {
    if (!ref.mounted) return;
    _applyCoordinates(position.latitude, position.longitude);
    _lastFixAt = _now();
    final double speed = position.speed;
    if (speed.isFinite && speed >= 0) {
      _speedKmh = speed * 3.6;
    }
    _scheduleBlackoutCheck();
    _recompute();
  }

  void _applyCoordinates(double latitude, double longitude) {
    if (latitude < -90 || latitude > 90) return;
    if (longitude < -180 || longitude > 180) return;
    _latitude = latitude;
    _longitude = longitude;
  }

  void _scheduleBlackoutCheck() {
    _blackoutTimer?.cancel();
    _blackoutTimer = null;
    if (_speedKmh <= SolarThemeEngine.tunnelSpeedThresholdKmh) return;
    // If no newer fix arrives before the stale threshold while still driving
    // above the threshold, the GPS blackout is treated as a tunnel.
    _blackoutTimer = Timer(SolarThemeEngine.tunnelFixStaleAfter, () {
      if (!ref.mounted) return;
      _recompute();
    });
  }

  void _clearTunnel() {
    _blackoutTimer?.cancel();
    _blackoutTimer = null;
    _lastFixAt = null;
    _speedKmh = 0;
    _recompute();
  }

  bool _isBlackoutActive(DateTime now) {
    if (_engineTunnel) return true;
    final DateTime? lastFixAt = _lastFixAt;
    if (lastFixAt == null) return false;
    if (_speedKmh <= SolarThemeEngine.tunnelSpeedThresholdKmh) return false;
    return now.difference(lastFixAt) >= SolarThemeEngine.tunnelFixStaleAfter;
  }

  SolarThemeState _evaluate() {
    final DateTime now = _now();
    return SolarThemeEngine.evaluate(
      dateTime: now,
      latitude: _latitude,
      longitude: _longitude,
      currentSpeedKmh: _speedKmh,
      tunnelBlackout: _isBlackoutActive(now),
    );
  }

  void _recompute() {
    if (!ref.mounted) return;
    final SolarThemeState next = _evaluate();
    if (next != state) state = next;
  }
}

class FontScaleController extends Notifier<FontScalePreset> {
  @override
  FontScalePreset build() =>
      ref.watch(settingsRepositoryProvider).fontScalePreset;

  Future<void> setFontScale(FontScalePreset preset) async {
    await ref.read(settingsRepositoryProvider).setFontScalePreset(preset);
    state = preset;
  }
}

/// Exposes the device's location availability and drives the user to the right
/// OS surface when location access is missing.
class LocationStatusNotifier extends AsyncNotifier<LocationStatus> {
  @override
  Future<LocationStatus> build() => _read();

  Future<LocationStatus> _read() async {
    final LocationService service = ref.read(locationServiceProvider);
    final bool serviceEnabled = await service.isServiceEnabled();
    final LocationPermission permission = await service.checkPermission();
    return LocationStatus(
      serviceEnabled: serviceEnabled,
      permission: permission,
    );
  }

  /// Re-reads the status without flashing a loading state (used on resume).
  Future<void> refresh() async {
    try {
      state = AsyncValue<LocationStatus>.data(await _read());
    } catch (error, stackTrace) {
      state = AsyncValue<LocationStatus>.error(error, stackTrace);
    }
  }

  /// Sends the user to the right place to grant location access:
  /// - GPS switched off → the system location settings screen.
  /// - Permission permanently denied → this app's settings screen.
  /// - Otherwise → the runtime permission dialog.
  Future<void> requestAccessFromUser() async {
    final LocationService service = ref.read(locationServiceProvider);
    final LocationStatus? status = state.value;
    if (status != null) {
      if (!status.serviceEnabled) {
        await service.openLocationSettings();
      } else if (!status.permissionGranted) {
        if (status.permission == LocationPermission.deniedForever) {
          await service.openAppSettings();
        } else {
          await service.requestPermission();
        }
      }
    }
    await refresh();
  }
}

// ---------------------------------------------------------------------------
// Daily GPS tracking
// ---------------------------------------------------------------------------

/// Persists the Settings toggle for daily GPS tracking.
class GpsTrackingEnabledController extends Notifier<bool> {
  @override
  bool build() {
    if (!ref.watch(automotionAvailableProvider)) return false;
    return ref.watch(settingsRepositoryProvider).isGpsTrackingEnabled;
  }

  Future<void> setEnabled(bool value) async {
    if (!ref.read(automotionAvailableProvider)) return;
    await ref.read(settingsRepositoryProvider).setGpsTrackingEnabled(value);
    state = value;
    syncNativeTrackingPreferences(ref);
  }
}

/// Immutable snapshot shown by the daily GPS summary tile.
class GpsTrackingState {
  const GpsTrackingState({
    required this.enabled,
    required this.active,
    required this.totalKm,
    required this.maxSpeedKmh,
    required this.currentSpeedKmh,
    required this.unavailable,
    this.failure = TrackStartFailure.none,
  });

  /// Whether the daily GPS toggle is currently on.
  final bool enabled;

  /// Whether the position stream is live right now.
  final bool active;

  /// Distance covered today, in kilometres.
  final double totalKm;

  /// Highest speed measured today, in km/h.
  final double maxSpeedKmh;

  /// Speed of the most recent fix, in km/h.
  final double currentSpeedKmh;

  /// True when tracking could not start (GPS off / permission denied).
  final bool unavailable;

  /// Why the last start attempt failed, or [TrackStartFailure.none].
  final TrackStartFailure failure;

  GpsTrackingState copyWith({
    bool? enabled,
    bool? active,
    double? totalKm,
    double? maxSpeedKmh,
    double? currentSpeedKmh,
    bool? unavailable,
    TrackStartFailure? failure,
  }) {
    return GpsTrackingState(
      enabled: enabled ?? this.enabled,
      active: active ?? this.active,
      totalKm: totalKm ?? this.totalKm,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      unavailable: unavailable ?? this.unavailable,
      failure: failure ?? this.failure,
    );
  }
}

/// Bridges the [GpsTrackerService] stream into a widget-friendly state.
///
/// [build] watches the enabled toggle and reconciles the tracker against it
/// through a single serialized queue, so flipping the toggle can never
/// interleave a `stop()` with the `start()` that follows it.
class GpsTrackingController extends Notifier<GpsTrackingState> {
  @override
  GpsTrackingState build() {
    if (!ref.watch(automotionAvailableProvider)) {
      return const GpsTrackingState(
        enabled: false,
        active: false,
        totalKm: 0,
        maxSpeedKmh: 0,
        currentSpeedKmh: 0,
        unavailable: false,
      );
    }
    final bool enabled = ref.watch(gpsTrackingEnabledProvider);
    final GpsTrackerService tracker = ref.read(gpsTrackerProvider);
    final _LifecycleQueue queue = ref.read(_gpsLifecycleQueueProvider);
    // Real-time readout: every accepted fix (and the midnight rollover) lands
    // here, so distance / max speed move while tracking instead of only when
    // the toggle is flipped.
    final StreamSubscription<void> updates = tracker.changes.listen((_) {
      if (!ref.mounted) return;
      state = _snapshot(
        tracker,
        enabled: enabled,
        active: tracker.isTracking,
      ).copyWith(unavailable: state.unavailable, failure: state.failure);
    });
    ref.onDispose(updates.cancel);
    // The orchestrator's profiles drive this tracker's stream too: the GPS
    // tracker is the *other* position consumer, and before this it ignored the
    // FSM entirely, so a parked phone kept a live GPS stream open. Routing both
    // trackers through [applyEngineProfile] keeps one authority.
    final StreamSubscription<EngineProfile> engineProfiles = ref
        .read(adaptiveEngineOrchestratorProvider)
        .profiles
        .listen((EngineProfile profile) {
          if (!ref.mounted) return;
          final GpsTrackerService watched = ref.read(gpsTrackerProvider);
          if (!watched.isTracking) return;
          unawaited(queue.add(() => applyEngineProfile(watched, profile)));
        });
    ref.onDispose(engineProfiles.cancel);
    // The idle detector's verdict reaches the FSM through one shared bridge: a
    // parked device closes the position stream outright, and the accelerometer
    // is what wakes it up again.
    ref.read(idleOrchestratorBridgeProvider);
    // The transport classifier's verdicts are *evidence* for the FSM, not a
    // separate authority over the stream: feeding them to the orchestrator lets
    // it decide, and its profile is what reaches the tracker. Routing them
    // straight into `applySampling` (as this used to) would silently un-pause
    // an idle stream every time the classifier emitted, which is exactly the
    // background GPS drain the FSM exists to prevent.
    ref.listen<SamplingProfile>(adaptiveSamplingProvider, (
      SamplingProfile? previous,
      SamplingProfile next,
    ) {
      if (!ref.mounted || previous == next) return;
      final GpsTrackerService watched = ref.read(gpsTrackerProvider);
      if (!watched.isTracking) return;
      ref
          .read(adaptiveEngineOrchestratorProvider)
          .observe(
            EngineEvidence(
              trackingActive: true,
              speedMps: watched.currentSpeedKmh / 3.6,
              speedFresh: true,
            ),
          );
      unawaited(
        queue.add(
          () => applyEngineProfile(
            watched,
            ref.read(adaptiveEngineOrchestratorProvider).profile,
          ),
        ),
      );
    });
    // Start/stop is driven purely by the enabled flag and every action is
    // chained onto the shared queue. `build` re-runs on each toggle change, so
    // an on→off→on flick queues stop-then-start and the stop always finishes
    // before the start begins.
    unawaited(queue.add(() => _applyEnabled(tracker, enabled)));
    return _snapshot(tracker, enabled: enabled);
  }

  /// Starts the tracker (called when the toggle turns on or the app opens).
  Future<void> start() async {
    if (!ref.read(automotionAvailableProvider)) return;
    await ref
        .read(_gpsLifecycleQueueProvider)
        .add(() => _startNow(ref.read(gpsTrackerProvider)));
  }

  /// Stops the tracker and persists today's summary (toggle turned off).
  Future<void> stop() => ref
      .read(_gpsLifecycleQueueProvider)
      .add(() => _stopNow(ref.read(gpsTrackerProvider)));

  /// Reconciles the live tracker with [enabled]; runs on the serialized queue.
  Future<void> _applyEnabled(GpsTrackerService tracker, bool enabled) =>
      enabled ? _startNow(tracker) : _stopNow(tracker);

  Future<void> _startNow(GpsTrackerService tracker) async {
    if (!tracker.isTracking) {
      // Shape the first platform request with the profile the FSM already
      // holds, so the tracker never opens at the unprofiled baseline (see the
      // note in `AutoMotionController._startNow`).
      await applyEngineProfile(
        tracker,
        ref.read(adaptiveEngineOrchestratorProvider).profile,
      );
      if (!ref.mounted) return;
    }
    final bool started = await tracker.start(
      locations: ref.read(locationServiceProvider),
    );
    if (!ref.mounted) return;
    state = _snapshot(
      tracker,
      enabled: true,
      active: started,
    ).copyWith(unavailable: !started, failure: tracker.failure);
    if (started) {
      // Tell the FSM a trip is live *before* the stream is opened, so the
      // orchestrator's first profile is the one that shapes it. Without this the
      // FSM still believes nothing is tracking and answers `idleStandby` for a
      // trip that is actually running.
      ref
          .read(adaptiveEngineOrchestratorProvider)
          .observe(
            EngineEvidence(
              trackingActive: true,
              speedMps: tracker.currentSpeedKmh / 3.6,
              speedFresh: true,
            ),
          );
      await _startAdaptiveSampling(tracker);
    }
    await _syncForegroundTracking();
  }

  Future<void> _stopNow(GpsTrackerService tracker) async {
    await tracker.stop();
    if (!ref.mounted) return;
    // The trip is over: the FSM must not keep a driving profile (or a live
    // location stream) alive for a session that no longer exists.
    ref.read(adaptiveEngineOrchestratorProvider).suspend();
    state = _snapshot(tracker, enabled: false);
    await _syncAdaptiveStack();
    await _syncForegroundTracking();
  }

  /// Starts the shared sensor-driven sampling stack alongside the tracker and
  /// applies the orchestrator's current profile, so the stream opens at the
  /// right cadence from the very first fix.
  ///
  /// The orchestrator's profile — not the transport profile — is authoritative
  /// here: a device that is idle when tracking begins must open *paused*, and
  /// only the FSM knows that. The transport profile would open a live
  /// GPS-grade stream and leave it open until the FSM happened to transition.
  Future<void> _startAdaptiveSampling(GpsTrackerService tracker) async {
    await _syncAdaptiveStack();
    if (!ref.mounted) return;
    await applyEngineProfile(
      tracker,
      ref.read(adaptiveEngineOrchestratorProvider).profile,
    );
  }

  /// Runs the native foreground service for exactly as long as one of the two
  /// trackers is live, so backgrounding MapNote never freezes the counters.
  Future<void> _syncForegroundTracking() async {
    if (!ref.mounted) return;
    await syncTrackingForegroundService(
      ref.read(gpsTrackerProvider),
      ref.read(autoMotionServiceProvider),
      ref.read(foregroundTrackingServiceProvider),
    );
  }

  /// Runs the sensor-driven sampling stack for exactly as long as one of the
  /// two trackers is live (see [AdaptiveTrackingStack]): classifier verdicts
  /// and the battery poll keep the adaptive profile honest without keeping
  /// the accelerometer hardware on for an idle toggle.
  Future<void> _syncAdaptiveStack() async {
    if (!ref.mounted) return;
    await ref
        .read(adaptiveTrackingStackProvider)
        .sync(
          needed:
              ref.read(gpsTrackerProvider).isTracking ||
              ref.read(autoMotionServiceProvider).isTracking,
          hub: ref.read(motionSensorHubProvider),
          classifier: ref.read(transportClassifierProvider),
          deadReckoning: ref.read(deadReckoningServiceProvider),
          sampling: ref.read(adaptiveSamplingProvider.notifier),
          idleDetector: ref.read(stationaryIdleDetectorProvider),
        );
  }

  GpsTrackingState _snapshot(
    GpsTrackerService tracker, {
    required bool enabled,
    bool active = false,
  }) {
    return GpsTrackingState(
      enabled: enabled,
      active: active,
      totalKm: tracker.totalDistanceKm,
      maxSpeedKmh: tracker.maxSpeedKmh,
      currentSpeedKmh: tracker.currentSpeedKmh,
      unavailable: false,
    );
  }
}

/// Brings the native foreground service in line with the live trackers: it
/// runs while either engine is recording and stops once both are off.
Future<void> syncTrackingForegroundService(
  GpsTrackerService gps,
  AutoMotionService motion,
  ForegroundTrackingService service,
) {
  return service.sync(needed: gps.isTracking || motion.isTracking);
}

/// Re-asserts the foreground service from the widget layer (app resume).
///
/// Android can refuse a foreground-service start while the app is backgrounded;
/// retrying as soon as MapNote is visible keeps long trips recording with the
/// screen off instead of silently degrading to in-app-only tracking.
Future<void> resyncTrackingForegroundService(WidgetRef ref) async {
  if (!ref.read(automotionAvailableProvider)) return;
  await syncTrackingForegroundService(
    ref.read(gpsTrackerProvider),
    ref.read(autoMotionServiceProvider),
    ref.read(foregroundTrackingServiceProvider),
  );
}

/// Mirrors the persisted GPS/AutoMotion toggles to Android SharedPreferences.
///
/// Native receivers cannot read Hive, so they rely on this mirror to decide
/// whether to restart the foreground service at boot or react to the system
/// location-provider broadcast. Best-effort and Android-only.
void syncNativeTrackingPreferences(Ref ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  unawaited(
    ref
        .read(foregroundTrackingServiceProvider)
        .syncPreferences(
          gpsTrackingEnabled:
              ref.read(automotionAvailableProvider) &&
              ref.read(settingsRepositoryProvider).isGpsTrackingEnabled,
          autoMotionEnabled:
              ref.read(automotionAvailableProvider) &&
              ref.read(settingsRepositoryProvider).isAutoMotionEnabled,
        ),
  );
}

/// Widget-layer variant of [syncNativeTrackingPreferences] (app lifecycle).
void syncNativeTrackingPreferencesFromWidget(WidgetRef ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  unawaited(
    ref
        .read(foregroundTrackingServiceProvider)
        .syncPreferences(
          gpsTrackingEnabled:
              ref.read(automotionAvailableProvider) &&
              ref.read(settingsRepositoryProvider).isGpsTrackingEnabled,
          autoMotionEnabled:
              ref.read(automotionAvailableProvider) &&
              ref.read(settingsRepositoryProvider).isAutoMotionEnabled,
        ),
  );
}

/// Applies the tracking accuracy mode for MapNote's visibility to both daily
/// trackers: best available while the app is on screen, `balanced` while it is
/// backgrounded (see `LocationService.backgroundTrackingLocationSettings`), so
/// the receiver's duty cycle — and the battery — drops with the screen.
///
/// Each tracker flushes today's distance to Hive before re-opening its stream,
/// so a battery-optimisation kill immediately after backgrounding cannot drop
/// an already-accepted position. Both calls run on the trackers' own
/// serialized lifecycle queues, so a power-mode switch can never interleave
/// with a concurrent `start()`/`stop()`; a tracker that is not running simply
/// ignores the switch.
Future<void> applyTrackingPowerMode(
  WidgetRef ref, {
  required bool backgrounded,
}) async {
  if (!ref.read(automotionAvailableProvider)) return;
  final GpsTrackerService gps = ref.read(gpsTrackerProvider);
  final AutoMotionService motion = ref.read(autoMotionServiceProvider);
  await ref
      .read(_gpsLifecycleQueueProvider)
      .add(() => gps.setPowerMode(backgrounded: backgrounded));
  await ref
      .read(_autoMotionLifecycleQueueProvider)
      .add(() => motion.setPowerMode(backgrounded: backgrounded));
}

/// Applies an [EngineProfile] to a tracker's live stream.
///
/// The profile is the central FSM's decision about what the location subsystem
/// should be doing, so the three levers travel together and are translated in
/// exactly one place: the request interval, the movement filter, the accuracy
/// tier and — for `idleStandby` — the outright closure of the platform stream
/// (`paused`). Passing a profile through this helper is what keeps the
/// orchestrator's verdict authoritative over the coarser transport profile.
///
/// `transportSpeed` is derived from the state rather than hardcoded: only a
/// confirmed drive may lift the background accuracy cap to GPS grade (see
/// `GpsTrackerService._effectiveAccuracy`). A hardcoded `true` would hand out
/// GPS-grade fixes to a parked phone — the "frequently checks your location"
/// OS warning.
Future<void> applyEngineProfile(SamplingTarget tracker, EngineProfile profile) {
  return tracker.applySampling(
    interval: profile.locationInterval,
    accuracy: profile.accuracy,
    distanceFilter: profile.distanceFilterMeters,
    transportSpeed: profile.state == EngineState.activeDriveAnalytics,
    paused: profile.locationPaused,
  );
}

// ---------------------------------------------------------------------------
// AutoMotion
// ---------------------------------------------------------------------------

/// Persists the Settings toggle for AutoMotion.
class AutoMotionEnabledController extends Notifier<bool> {
  @override
  bool build() {
    if (!ref.watch(automotionAvailableProvider)) return false;
    return ref.watch(settingsRepositoryProvider).isAutoMotionEnabled;
  }

  Future<void> setEnabled(bool value) async {
    if (!ref.read(automotionAvailableProvider)) return;
    await ref.read(settingsRepositoryProvider).setAutoMotionEnabled(value);
    state = value;
    syncNativeTrackingPreferences(ref);
  }
}

/// Immutable snapshot shown by the AutoMotion dashboard card.
class AutoMotionState {
  const AutoMotionState({
    required this.enabled,
    required this.active,
    required this.totalKm,
    required this.maxSpeedKmh,
    required this.currentSpeedKmh,
    required this.unavailable,
    this.failure = TrackStartFailure.none,
    this.walkKm = 0,
    this.runKm = 0,
    this.vehicleKm = 0,
    this.walkDurationSeconds = 0,
    this.runDurationSeconds = 0,
    this.vehicleDurationSeconds = 0,
    this.stepCount = 0,
  });

  /// Whether the AutoMotion toggle is currently on.
  final bool enabled;

  /// Whether the position stream is live right now.
  final bool active;

  /// Distance recorded today, in kilometres.
  final double totalKm;

  /// Highest speed recorded today, in km/h.
  final double maxSpeedKmh;

  /// Speed of the most recent fix, in km/h.
  final double currentSpeedKmh;

  /// True when tracking could not start (GPS off / permission denied).
  final bool unavailable;

  /// Why the last start attempt failed, or [TrackStartFailure.none].
  final TrackStartFailure failure;

  final double walkKm;
  final double runKm;
  final double vehicleKm;
  final int walkDurationSeconds;
  final int runDurationSeconds;
  final int vehicleDurationSeconds;

  /// Steps the hardware pedometer counted today (walk + run segments).
  final int stepCount;

  AutoMotionState copyWith({
    bool? enabled,
    bool? active,
    double? totalKm,
    double? maxSpeedKmh,
    double? currentSpeedKmh,
    bool? unavailable,
    TrackStartFailure? failure,
    double? walkKm,
    double? runKm,
    double? vehicleKm,
    int? walkDurationSeconds,
    int? runDurationSeconds,
    int? vehicleDurationSeconds,
    int? stepCount,
  }) {
    return AutoMotionState(
      enabled: enabled ?? this.enabled,
      active: active ?? this.active,
      totalKm: totalKm ?? this.totalKm,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      unavailable: unavailable ?? this.unavailable,
      failure: failure ?? this.failure,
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
}

/// Bridges the [AutoMotionService] stream into a widget-friendly state.
///
/// [build] watches the enabled toggle and reconciles the tracker against it
/// through a single serialized queue, so flipping the toggle can never
/// interleave a `stop()` with the `start()` that follows it.
class AutoMotionController extends Notifier<AutoMotionState> {
  @override
  AutoMotionState build() {
    if (!ref.watch(automotionAvailableProvider)) {
      return const AutoMotionState(
        enabled: false,
        active: false,
        totalKm: 0,
        maxSpeedKmh: 0,
        currentSpeedKmh: 0,
        unavailable: false,
      );
    }
    final bool enabled = ref.watch(autoMotionEnabledProvider);
    final AutoMotionService tracker = ref.read(autoMotionServiceProvider);
    final _LifecycleQueue queue = ref.read(_autoMotionLifecycleQueueProvider);
    // Real-time readout: every accepted fix (and the midnight rollover) lands
    // here, so the dashboard / Settings numbers move while tracking.
    final StreamSubscription<void> updates = tracker.changes.listen((_) {
      if (!ref.mounted) return;
      state = _snapshot(
        tracker,
        enabled: enabled,
        active: tracker.isTracking,
      ).copyWith(unavailable: state.unavailable, failure: state.failure);
      // Every accepted fix is also the gate's only speed witness.
      _observeGateSpeed(tracker);
    });
    ref.onDispose(updates.cancel);
    // The transport classifier's verdicts gate the driving-behavior analyzer
    // to vehicle trips; a disposed controller must stop consuming them. (The
    // verdicts reach the adaptive sampling profile through the shared
    // [AdaptiveTrackingStack], which outlives this controller while either
    // tracker records.)
    final TransportClassifier classifier = ref.read(
      transportClassifierProvider,
    );
    final MotionBehaviorAnalyzer analyzer = ref.read(
      motionBehaviorAnalyzerProvider,
    );
    final StreamSubscription<TransportMode> modes = classifier.modes.listen((
      TransportMode mode,
    ) {
      if (!ref.mounted) return;
      analyzer.observeTransport(mode);
      // **Evidence only — never an activity verdict.** The transport classifier
      // below riding speed cannot tell a gait it failed to recognise from a
      // car: its decision order falls through to `vehicle` for any non-still,
      // non-rhythmic window, and a hand-held walk is exactly that. Feeding that
      // straight in as `activityState: vehicleDriving` therefore held the FSM in
      // `activeDriveAnalytics` for the whole measured walk (1 s / HIGH_ACCURACY,
      // `MONITOR_HIGH_POWER_LOCATION (running)`), the exact background drain
      // §6 exists to prevent. The activity gate (`ActivityStateManager`, which
      // requires speed *and* held vehicle-range vibration and rejects step
      // cadence) is the single authority and reaches the FSM through
      // [_onActivityState]; this listener only steers the analyzer's own view.
    });
    ref.onDispose(modes.cancel);
    // The idle detector's verdict reaches the FSM through one shared bridge: a
    // parked device closes the position stream outright, and the accelerometer
    // is what wakes it up again.
    ref.read(idleOrchestratorBridgeProvider);
    // Orchestrator-driven cadence: when the central FSM reaches a decisive
    // state (idle, driving, tunnel) its profile *overrides* the transport-driven
    // adaptive profile, because it knows more — it has the activity gate's
    // verdict and the fix age, not just a transport mode. Idle closes the
    // stream outright (the OS "frequently checks your location" warning),
    // driving tightens it to 1 s / 0 m at `bestForNavigation` GPS grade to
    // capture turns and
    // braking, and a tunnel keeps asking at a middle cadence without hammering
    // the radio.
    final StreamSubscription<EngineProfile> engineProfiles = ref
        .read(adaptiveEngineOrchestratorProvider)
        .profiles
        .listen((EngineProfile profile) {
          if (!ref.mounted) return;
          final AutoMotionService watched = ref.read(autoMotionServiceProvider);
          if (!watched.isTracking) return;
          unawaited(queue.add(() => applyEngineProfile(watched, profile)));
        });
    ref.onDispose(engineProfiles.cancel);
    // The transport classifier's verdicts are *evidence* for the FSM, not a
    // separate authority over the stream (see the GPS controller for the full
    // rationale): applying them directly would un-pause an idle stream every
    // time the classifier emitted.
    ref.listen<SamplingProfile>(adaptiveSamplingProvider, (
      SamplingProfile? previous,
      SamplingProfile next,
    ) {
      if (!ref.mounted || previous == next) return;
      final AutoMotionService watched = ref.read(autoMotionServiceProvider);
      if (!watched.isTracking) return;
      ref
          .read(adaptiveEngineOrchestratorProvider)
          .observe(
            EngineEvidence(
              trackingActive: true,
              speedMps: watched.currentSpeedKmh / 3.6,
              speedFresh: true,
            ),
          );
      unawaited(
        queue.add(
          () => applyEngineProfile(
            watched,
            ref.read(adaptiveEngineOrchestratorProvider).profile,
          ),
        ),
      );
    });
    _lastIdleRelaxed = false;

    /// Phase-2 telemetry wiring: accelerometer motion is the wake signal for
    /// the idle power saver (linear acceleration = |a| − 1 g), and the
    /// engine's relaxed verdict is applied to the tracker's poll interval.
    final LiveTelemetryEngine liveEngine = ref.read(
      liveTelemetryEngineProvider,
    );
    final StreamSubscription<AccelerometerSample> accelerometerSub = ref
        .read(motionSensorHubProvider)
        .accelerometer
        .listen((AccelerometerSample sample) {
          final double magnitude = math.sqrt(
            sample.x * sample.x + sample.y * sample.y + sample.z * sample.z,
          );
          liveEngine.observeAcceleration(
            linearAccelerationMs2: (magnitude - 9.81).abs(),
            timestamp: sample.at,
          );
        });
    ref.onDispose(accelerometerSub.cancel);
    final StreamSubscription<LiveTelemetryState> telemetrySub = liveEngine
        .changes
        .listen((LiveTelemetryState telemetry) {
          if (!ref.mounted) return;
          final AutoMotionService watched = ref.read(
            autoMotionServiceProvider,
          );
          if (!watched.isTracking) return;
          final bool relaxed = telemetry.idlePowerSaver;
          if (relaxed == _lastIdleRelaxed) return;
          _lastIdleRelaxed = relaxed;
          unawaited(queue.add(() => watched.setIdlePowerSaver(relaxed)));
        });
    ref.onDispose(telemetrySub.cancel);

    // Start/stop is driven purely by the enabled flag and every action is
    // chained onto the shared queue, so an on→off→on flick can no longer race
    // a stray stop against the next start on the one shared tracker.
    unawaited(queue.add(() => _applyEnabled(tracker, enabled)));
    return _snapshot(tracker, enabled: enabled);
  }

  /// The gate's activity verdicts, while a trip records. Lives here rather than
  /// in a provider because it must be created and cancelled with the trip.
  StreamSubscription<ActivityState>? _gateStates;

  /// Last idle-power-saver verdict handed to the tracker.
  bool _lastIdleRelaxed = false;

  /// Hands the gate the Doppler speed of the fix that just landed.
  ///
  /// The gate opens on speed **and** held vehicle-range vibration, so the speed
  /// half is not optional: without it `ActivityStateManager` can never leave
  /// `stationaryOrWalking` (a cold start has no reading, and every "fast
  /// enough" test then fails), which is exactly how the app ended up with the
  /// transport classifier as its only — and wrong — vehicle authority. Measured
  /// on device: walking, the FSM sat in `activeDriveAnalytics`.
  ///
  /// Fed from [AutoMotionState]'s own change stream, so the gate always judges
  /// against the reading from the most recent accepted fix and nothing polls.
  void _observeGateSpeed(AutoMotionService tracker) {
    if (!tracker.isTracking) return;
    ref.read(motionGateProvider).observeSpeed(tracker.currentSpeedKmh / 3.6);
  }

  /// Translates one gate verdict into orchestrator evidence.
  ///
  /// The gate already rejects pedestrian gaits, so a `vehicleDriving` verdict is
  /// the strongest "we are in a car" signal the app has; everything else is
  /// still-or-walking. The GPS speed is attached so the FSM's own movement test
  /// has a fresh reading.
  void _onActivityState(ActivityState state) {
    if (!ref.mounted) return;
    final AutoMotionService tracker = ref.read(autoMotionServiceProvider);
    ref
        .read(adaptiveEngineOrchestratorProvider)
        .observe(
          EngineEvidence(
            trackingActive: tracker.isTracking,
            activityState: state,
            speedMps: tracker.currentSpeedKmh / 3.6,
            speedFresh: true,
          ),
        );
  }

  /// Starts the tracker (called when the toggle turns on or the app opens).
  Future<void> start() async {
    if (!ref.read(automotionAvailableProvider)) return;
    await ref
        .read(_autoMotionLifecycleQueueProvider)
        .add(() => _startNow(ref.read(autoMotionServiceProvider)));
  }

  /// Reconciles the live tracker with [enabled]; runs on the serialized queue.
  Future<void> _applyEnabled(AutoMotionService tracker, bool enabled) =>
      enabled ? _startNow(tracker) : _idleNow(tracker);

  Future<void> _startNow(AutoMotionService tracker) async {
    // `_applyEnabled` re-runs on every rebuild and `tracker.start()`
    // short-circuits when it is already live, so the off→on transition is what
    // defines a trip: without this check `automotion_trip_started` would fire
    // on every rebuild while AutoMotion is enabled.
    final bool wasTracking = tracker.isTracking;
    if (!wasTracking) {
      // Shape the first platform request with the profile the FSM already holds
      // (AGENT_SKILLS §6: every start path applies the orchestrator's *current*
      // profile, never waits for an emission). Opening at the unprofiled
      // baseline and swapping the handle a tick later is not harmless: the
      // plugin registers a request asynchronously, so a baseline handle closed
      // before that registration lands still registers afterwards and nothing
      // remains to remove it — a permanent high-accuracy request on a parked
      // phone.
      await applyEngineProfile(
        tracker,
        ref.read(adaptiveEngineOrchestratorProvider).profile,
      );
      if (!ref.mounted) return;
    }
    final bool started = await tracker.start(
      locations: ref.read(locationServiceProvider),
    );
    if (!ref.mounted) return;
    if (started && !wasTracking) {
      // A new trip starts with a clean driving-event slate; the previous
      // trip's maneuvers already live in the local health log.
      ref.read(drivingEventsProvider.notifier).clear();
      // The classifier's window belongs to the trip too: carrying it over
      // would classify the parking-lot exit together with the last 2.56 s of
      // the previous trip.
      ref.read(mlClassifierIsolateProvider).clear();
      // Tell the FSM a trip is live before the stream is shaped, so its first
      // profile is the one applied (see the GPS controller's `_startNow`).
      ref
          .read(adaptiveEngineOrchestratorProvider)
          .observe(
            EngineEvidence(
              trackingActive: true,
              speedMps: tracker.currentSpeedKmh / 3.6,
              speedFresh: true,
            ),
          );
      unawaited(
        ref
            .read(analyticsServiceProvider)
            .logEvent(AnalyticsEvents.autoMotionTripStarted),
      );
      await _startIntelligentTracking(tracker);
      if (!ref.mounted) return;
    }
    state = _snapshot(
      tracker,
      enabled: true,
      active: started,
    ).copyWith(unavailable: !started, failure: tracker.failure);
    await _syncForegroundTracking();
  }

  /// Starts the AutoMotion-owned pieces of the sensor stack alongside the
  /// tracker — the driving-behavior analyzer watches the shared
  /// accelerometer feed for harsh maneuvers, and the on-device classifier
  /// buffers that same feed through its vehicle-frame alignment — then
  /// reconciles the shared sampling stack (transport classifier, dead
  /// reckoning, battery poll; see [AdaptiveTrackingStack]) and applies the
  /// current profile so the stream opens at the right cadence from the first
  /// fix.
  Future<void> _startIntelligentTracking(AutoMotionService tracker) async {
    final MotionBehaviorAnalyzer analyzer = ref.read(
      motionBehaviorAnalyzerProvider,
    );
    // Instantiate the events notifier before the first fix can arrive, so
    // maneuvers are captured even while the dashboard is closed.
    ref.read(drivingEventsProvider.notifier);
    // Gate first: its gated stream is what both the analyzer and the classifier
    // subscribe to, so it must be open before they start listening or their
    // first samples would arrive through the raw hub and defeat the gate.
    final MotionGate gate = ref.read(motionGateProvider);
    gate.reset();
    await gate.start();
    // Feed the orchestrator the gate's *own* verdict — the authoritative
    // activity evidence — rather than the coarser transport classifier. The
    // gate sees the raw feed and the GPS speed, so its transitions are what
    // should open or close the location stream. Subscribed here (not in build)
    // because the gate only runs while a trip is recording; it is cancelled
    // with the trip in [_stopIntelligentTracking].
    _gateStates?.cancel();
    _gateStates = gate.manager.states.listen(_onActivityState);
    await analyzer.start();
    await ref.read(mlClassifierIsolateProvider).start();
    await _syncAdaptiveStack();
    if (!ref.mounted) return;
    await applyEngineProfile(
      tracker,
      ref.read(adaptiveEngineOrchestratorProvider).profile,
    );
  }

  /// Stops the AutoMotion-owned analyzer when tracking ends and reconciles
  /// the shared sampling stack, which releases the hardware feed and the
  /// battery poll once neither tracker records any more. The detected events
  /// themselves stay on show until the next trip resets them.
  Future<void> _stopIntelligentTracking() async {
    final MotionBehaviorAnalyzer analyzer = ref.read(
      motionBehaviorAnalyzerProvider,
    );
    await _gateStates?.cancel();
    _gateStates = null;
    await analyzer.stop();
    await ref.read(mlClassifierIsolateProvider).stop();
    // Shut the gate too, so nothing keeps judging windows once no trip records.
    await ref.read(motionGateProvider).stop();
    ref.read(adaptiveEngineOrchestratorProvider).suspend();
    await _syncAdaptiveStack();
  }

  /// Called while AutoMotion is switched off. Persists anything still in
  /// memory (if the toggle was just turned off mid-session), then loads today's
  /// stored totals so the paused card still reflects the day's motion.
  Future<void> _idleNow(AutoMotionService tracker) async {
    // Mirror of the start guard: only a live→off transition is a trip end, so
    // the idle reconciliation that runs on every rebuild while AutoMotion is
    // switched off never emits a spurious `automotion_trip_ended`.
    final bool wasTracking = tracker.isTracking;
    await tracker.stop();
    await _stopIntelligentTracking();
    await tracker.resyncFromStore();
    if (!ref.mounted) return;
    if (wasTracking) {
      unawaited(
        ref
            .read(analyticsServiceProvider)
            .logEvent(AnalyticsEvents.autoMotionTripEnded),
      );
    }
    state = _snapshot(tracker, enabled: false);
    await _syncForegroundTracking();
  }

  /// Runs the native foreground service for exactly as long as one of the two
  /// trackers is live, so backgrounding MapNote never freezes the counters.
  Future<void> _syncForegroundTracking() async {
    if (!ref.mounted) return;
    await syncTrackingForegroundService(
      ref.read(gpsTrackerProvider),
      ref.read(autoMotionServiceProvider),
      ref.read(foregroundTrackingServiceProvider),
    );
  }

  /// Runs the sensor-driven sampling stack for exactly as long as one of the
  /// two trackers is live (see [AdaptiveTrackingStack]).
  Future<void> _syncAdaptiveStack() async {
    if (!ref.mounted) return;
    await ref
        .read(adaptiveTrackingStackProvider)
        .sync(
          needed:
              ref.read(gpsTrackerProvider).isTracking ||
              ref.read(autoMotionServiceProvider).isTracking,
          hub: ref.read(motionSensorHubProvider),
          classifier: ref.read(transportClassifierProvider),
          deadReckoning: ref.read(deadReckoningServiceProvider),
          sampling: ref.read(adaptiveSamplingProvider.notifier),
          idleDetector: ref.read(stationaryIdleDetectorProvider),
        );
  }

  AutoMotionState _snapshot(
    AutoMotionService tracker, {
    required bool enabled,
    bool active = false,
  }) {
    final DailyGpsSummary? today = ref
        .read(autoMotionDataSourceProvider)
        .summaryFor(DailyGpsSummary.dayOf(DateTime.now()));
    return AutoMotionState(
      enabled: enabled,
      active: active,
      totalKm: tracker.totalDistanceKm,
      maxSpeedKmh: tracker.maxSpeedKmh,
      currentSpeedKmh: tracker.currentSpeedKmh,
      unavailable: false,
      walkKm: today?.walkKm ?? 0,
      runKm: today?.runKm ?? 0,
      vehicleKm: today?.vehicleKm ?? 0,
      walkDurationSeconds: today?.walkDurationSeconds ?? 0,
      runDurationSeconds: today?.runDurationSeconds ?? 0,
      vehicleDurationSeconds: today?.vehicleDurationSeconds ?? 0,
      // While recording, read the engine's live step tally so a walk indoors
      // (no accepted fix, so no fresh persisted summary yet) still moves the
      // card; once stopped — or on a phone with no pedometer, where the live
      // tally is always 0 — the persisted summary is the source.
      stepCount: tracker.isTracking && tracker.countsLiveSteps
          ? tracker.stepsToday
          : today?.stepCount ?? 0,
    );
  }
}

// ---------------------------------------------------------------------------
// Driving events & route path
// ---------------------------------------------------------------------------

/// Fires after every accepted AutoMotion fix (and the midnight rollover).
///
/// The dashboard's trip-route card watches this purely as a repaint trigger:
/// the path itself is read from `autoMotionServiceProvider.smoothedPath`.
/// Each notification carries an incrementing tick because Riverpod's
/// `AsyncData<void>` states all compare equal — a bare `StreamProvider<void>`
/// would notify dependents only once (the very first event, from the
/// controller's idle reconcile) and the card would then never repaint, no
/// matter how many fixes arrived.
final StreamProvider<int> autoMotionFixesProvider = StreamProvider<int>((
  Ref ref,
) {
  int tick = 0;
  return ref.watch(autoMotionServiceProvider).changes.map((_) => tick++);
});

// ---------------------------------------------------------------------------
// Route map & milestones (AutoMotion dashboard)
// ---------------------------------------------------------------------------

/// The day's route distilled into timeline milestones (start, sustained
/// stops, end), recomputed whenever a fix lands.
///
/// Derived, not stored: the source of truth stays `AutoMotionService`'s
/// smoothed path, so this provider adds no Hive schema. Watching
/// [autoMotionFixesProvider] is what re-runs the detection on every accepted
/// fix and on the midnight rollover.
final Provider<List<RouteMilestone>> routeMilestonesProvider =
    Provider<List<RouteMilestone>>((Ref ref) {
      ref.watch(autoMotionFixesProvider);
      return detectMilestones(ref.read(autoMotionServiceProvider).smoothedPath);
    });

/// Session-scoped reverse-geocode cache backing [routeMilestoneNamesProvider].
final Provider<MilestoneNameResolver> milestoneNameResolverProvider =
    Provider<MilestoneNameResolver>(
      (Ref ref) =>
          MilestoneNameResolver(geocoding: ref.watch(geocodingServiceProvider)),
    );

/// Resolved place names for the current route's milestones, keyed by
/// [RouteMilestone.coordinateKey].
///
/// Absent keys mean "not resolved yet (or ever — offline)" and the timeline
/// renders the milestone's kind label instead; names upgrade in place as the
/// geocoder answers. Resolution is kicked off by this notifier itself, so the
/// widget layer stays declarative and a cache hit rebuilds synchronously with
/// no loading flicker.
final NotifierProvider<RouteMilestoneNames, Map<String, String?>>
routeMilestoneNamesProvider =
    NotifierProvider<RouteMilestoneNames, Map<String, String?>>(
      RouteMilestoneNames.new,
    );

/// Watches the milestones and fills the name map from the resolver cache,
/// requesting whatever is still missing (deduplicated, serialised, and
/// negative-cached by the resolver itself).
class RouteMilestoneNames extends Notifier<Map<String, String?>> {
  @override
  Map<String, String?> build() {
    final List<RouteMilestone> milestones = ref.watch(routeMilestonesProvider);
    final MilestoneNameResolver resolver = ref.read(
      milestoneNameResolverProvider,
    );
    final Map<String, String?> known = resolver.cached(milestones);
    final List<RouteMilestone> missing = <RouteMilestone>[
      for (final RouteMilestone milestone in milestones)
        if (!known.containsKey(milestone.coordinateKey)) milestone,
    ];
    if (missing.isNotEmpty) {
      unawaited(
        resolver.resolve(missing).then((_) {
          if (!ref.mounted) return;
          // Re-read the *current* milestones: more fixes may have arrived
          // while the geocoder was answering.
          state = resolver.cached(ref.read(routeMilestonesProvider));
        }),
      );
    }
    return known;
  }
}

/// Detected maneuvers (hard braking / harsh acceleration from the speed
/// timeline, plus classified turns and road-surface events) so far in the
/// current trip, oldest-first — a mirror of the analyzer's own history.
final NotifierProvider<DrivingEventsNotifier, List<DrivingEvent>>
drivingEventsProvider =
    NotifierProvider<DrivingEventsNotifier, List<DrivingEvent>>(
      DrivingEventsNotifier.new,
    );

/// Bridges [MotionBehaviorAnalyzer.onEvent] into widget-friendly state.
///
/// The subscription lives here (not in the UI) so maneuvers are captured even
/// while the dashboard is closed; every event is also mirrored into the
/// privacy-safe local health log (kind + magnitude + duration only — never a
/// location). [clear] starts a new trip's slate and is driven by
/// `AutoMotionController` the moment a trip begins.
class DrivingEventsNotifier extends Notifier<List<DrivingEvent>> {
  @override
  List<DrivingEvent> build() {
    final MotionBehaviorAnalyzer analyzer = ref.read(
      motionBehaviorAnalyzerProvider,
    );
    final StreamSubscription<DrivingEvent> detected = analyzer.onEvent.listen((
      DrivingEvent event,
    ) {
      if (!ref.mounted) return;
      // The analyzer adds the event to its own list before emitting, so this
      // keeps one source of truth instead of appending twice.
      ref
          .read(appHealthLoggerProvider)
          .log(
            HealthEventType.drivingManeuver,
            data: <String, Object?>{
              'maneuver': event.type.name,
              'peak_mps2': event.peakMps2,
              'duration_ms': event.duration.inMilliseconds,
            },
          );
      state = List<DrivingEvent>.unmodifiable(analyzer.events);
    });
    ref.onDispose(detected.cancel);
    return List<DrivingEvent>.unmodifiable(analyzer.events);
  }

  /// Resets the trip's slate: the analyzer discards its events, armed
  /// windows and sensor windows, and the exposed list empties with it.
  void clear() {
    ref.read(motionBehaviorAnalyzerProvider).reset();
    state = const <DrivingEvent>[];
  }
}

/// The current trip's maneuvers **pinned to the route**, for the map overlay.
///
/// Derived on demand from two independent sources: the location-free
/// [drivingEventsProvider] log and the recorded route from
/// `AutoMotionService.smoothedPath`. Nothing is persisted — the pairing exists
/// only for as long as the dashboard needs to draw it, so the maneuver log
/// itself stays coordinate-free (AGENT_SKILLS.md §5).
///
/// Watching [autoMotionFixesProvider] keeps the placement fresh as the route
/// grows; `DrivingEventsNotifier.clear()` empties the source list when a new
/// trip starts, which empties this in the same rebuild.
final Provider<List<LocatedDrivingEvent>> locatedDrivingEventsProvider =
    Provider<List<LocatedDrivingEvent>>((Ref ref) {
      ref.watch(autoMotionFixesProvider);
      final List<DrivingEvent> events = ref.watch(drivingEventsProvider);
      if (events.isEmpty) return const <LocatedDrivingEvent>[];
      return DrivingEventLocator.locate(
        events: events,
        route: ref.read(autoMotionServiceProvider).smoothedPath,
      );
    });

/// Keeps the calm-driving recovery anchor for the current trip.
///
/// A harsh event starts the clock and marks the distance covered so far. Later
/// fixes (which rebuild this notifier through [autoMotionFixesProvider]) add
/// both time and distance to the calm window; the score only heals once both
/// clearing [MotionTuning.calmRecoveryStart] have elapsed. No timer runs while
/// the app is idle — recovery advances with real driving evidence.
class DrivingScoreNotifier extends Notifier<MotionScore> {
  int _signature = -1;
  DateTime? _lastEventAt;
  double _distanceAtLastEvent = 0;

  @override
  MotionScore build() {
    ref.watch(autoMotionFixesProvider);
    final List<DrivingEvent> events = ref.watch(drivingEventsProvider);
    final double distanceKm = ref
        .read(autoMotionServiceProvider)
        .totalDistanceKm;

    if (events.isEmpty) {
      _signature = 0;
      _lastEventAt = null;
      _distanceAtLastEvent = 0;
      return MotionScore.empty;
    }

    final DrivingEvent last = events.last;
    final int signature = Object.hash(
      events.length,
      last.type,
      last.peakMps2,
      last.startedAt,
      last.duration,
    );
    if (signature != _signature) {
      _signature = signature;
      _lastEventAt = last.startedAt;
      _distanceAtLastEvent = distanceKm;
    }

    final MotionScore base = MotionScore.from(events, distanceKm: distanceKm);
    final Duration calm = _lastEventAt == null
        ? Duration.zero
        : DateTime.now().difference(_lastEventAt!);
    return base.withRecovery(
      calm: calm,
      calmDistanceKm: distanceKm - _distanceAtLastEvent,
    );
  }
}

/// The current trip's driving score: the statistical maneuver score plus the
/// calm-driving credit earned since the last event.
///
/// Presentation-only and entirely local: a score, a band and per-kind counts,
/// with no coordinates and no identity (AGENT_SKILLS.md §5).
final NotifierProvider<DrivingScoreNotifier, MotionScore> motionScoreProvider =
    NotifierProvider<DrivingScoreNotifier, MotionScore>(
      DrivingScoreNotifier.new,
    );

/// Live G-force estimate from current motion speed & acceleration.
final Provider<double> currentGForceProvider = Provider<double>((Ref ref) {
  final List<DrivingEvent> events = ref.watch(drivingEventsProvider);
  if (events.isEmpty) return 1.0;
  final DrivingEvent latest = events.last;
  return (1.0 + (latest.peakMps2 / 9.81).abs()).clamp(0.5, 3.0);
});

/// Peak lateral G-force observed in the current trip.
final Provider<double> maxLateralGForceProvider = Provider<double>((Ref ref) {
  final List<DrivingEvent> events = ref.watch(drivingEventsProvider);
  if (events.isEmpty) return 0.0;
  double maxPeak = 0.0;
  for (final DrivingEvent e in events) {
    // Only a corner is lateral G. A hard brake or pothole can have a larger
    // peak magnitude, but folding it into "Max Lat G" mislabels the readout.
    if (e.type != DrivingEventType.sharpTurn) continue;
    if (e.peakMps2.abs() > maxPeak) {
      maxPeak = e.peakMps2.abs();
    }
  }
  return (maxPeak / 9.81).clamp(0.0, 2.0);
});

/// Provides the computed EcoScoreModel for the current trip.
final Provider<EcoScoreModel> ecoScoreModelProvider = Provider<EcoScoreModel>((
  Ref ref,
) {
  final MotionScore motionScore = ref.watch(motionScoreProvider);
  final double currentG = ref.watch(currentGForceProvider);
  final double maxLatG = ref.watch(maxLateralGForceProvider);

  return EcoScoreModel.fromMotionScore(
    motionScore,
    currentG: currentG,
    maxLatG: maxLatG,
  );
});

// ---------------------------------------------------------------------------
// AutoMotion history
// ---------------------------------------------------------------------------

/// AutoMotion's recorded days, newest-first, for the dashboard trip history.
///
/// Re-reads the Hive box whenever the tracker reports an accepted fix (and at
/// the midnight rollover), so today's row tracks the live totals and a new row
/// appears the moment a day rolls over — without reopening the screen.
class AutoMotionHistoryController extends Notifier<List<DailyGpsSummary>> {
  @override
  List<DailyGpsSummary> build() {
    final AutoMotionService tracker = ref.watch(autoMotionServiceProvider);
    final AutoMotionDataSource store = ref.watch(autoMotionDataSourceProvider);
    final StreamSubscription<void> updates = tracker.changes.listen((_) {
      if (!ref.mounted) return;
      state = store.all();
    });
    ref.onDispose(updates.cancel);
    return store.all();
  }
}

/// 7-day aggregates computed in RAM from the auto_motion_box store.
final Provider<AutoMotionAggregates>
autoMotionAggregates7dProvider = Provider<AutoMotionAggregates>((Ref ref) {
  // The history controller re-reads the store on every accepted fix, so
  // watching it is the dependency the old plain field reads only pretended to
  // have. Pass today explicitly so the window is stable inside this rebuild.
  ref.watch(autoMotionHistoryProvider);
  final AutoMotionDataSource store = ref.watch(autoMotionDataSourceProvider);
  return store.last7Days(endDate: DailyGpsSummary.dayOf(DateTime.now()));
});

/// 30-day aggregates computed in RAM from the auto_motion_box store.
final Provider<AutoMotionAggregates> autoMotionAggregates30dProvider =
    Provider<AutoMotionAggregates>((Ref ref) {
      ref.watch(autoMotionHistoryProvider);
      final AutoMotionDataSource store = ref.watch(
        autoMotionDataSourceProvider,
      );
      return store.last30Days(endDate: DailyGpsSummary.dayOf(DateTime.now()));
    });

/// Visit history for a saved coordinate, derived from AutoMotion's recorded
/// days.
///
/// Keyed by the coordinate pair so the place detail screen only recomputes when
/// its place changes; watching [autoMotionHistoryProvider] keeps it fresh as
/// new fixes arrive. Purely local and derived — no Hive key, no cloud call.
final ProviderFamily<PlaceVisitStats, ({double latitude, double longitude})>
placeVisitStatsProvider =
    Provider.family<PlaceVisitStats, ({double latitude, double longitude})>((
      Ref ref,
      ({double latitude, double longitude}) coordinate,
    ) {
      final List<DailyGpsSummary> history = ref.watch(
        autoMotionHistoryProvider,
      );
      return DailyTrackEngine.visitStatsForPlace(
        days: history,
        latitude: coordinate.latitude,
        longitude: coordinate.longitude,
      );
    });

/// Today's measured motion, as the Smart Insights agent reports it.
///
/// Reads today's day-keyed summary — [dailyMotionSummaryForDayProvider] — so the
/// insight reports *today* whatever day the Motion history screen is showing,
/// and re-runs whenever the tracker accepts a fix ([autoMotionFixesProvider]).
///
/// The numbers are the tracker's four persisted counters: the pedometer's steps
/// and their `× 0.75 m` / `× 0.95 m` distances, plus the GPS polyline of the
/// day's drives. Nothing is estimated from speed here.
final Provider<MotionSnapshot> todayMotionSnapshotProvider =
    Provider<MotionSnapshot>((Ref ref) {
      final DailyMotionSummary today = ref.watch(
        dailyMotionSummaryForDayProvider(DailyGpsSummary.dayOf(DateTime.now())),
      );
      if (today.isEmpty) return MotionSnapshot.none;
      return MotionSnapshot(
        walkingKm: today.walkingDistanceKm,
        runningKm: today.runningDistanceKm,
        vehicleKm: today.vehicleDistanceKm,
        steps: today.stepCount,
      );
    });

/// Resolves coordinates to human-readable area/neighborhood names (offline-first).
final FutureProvider<AreaResolverService> areaResolverServiceProvider =
    FutureProvider<AreaResolverService>((Ref ref) async {
  try {
    final box = await Hive.openBox<String>(AreaResolverService.cacheBoxName);
    return AreaResolverService(cacheBox: box);
  } catch (_) {
    return AreaResolverService();
  }
});

final FutureProvider<LiveAreaTracker> liveAreaTrackerProvider =
    FutureProvider<LiveAreaTracker>((Ref ref) async {
  final Box<dynamic> box = Hive.isBoxOpen(LiveAreaTracker.boxName)
      ? Hive.box<dynamic>(LiveAreaTracker.boxName)
      : await Hive.openBox<dynamic>(LiveAreaTracker.boxName);
  final AreaResolverService resolver = await ref.watch(areaResolverServiceProvider.future);
  final LiveAreaTracker tracker = LiveAreaTracker(box: box, areaResolver: resolver);
  ref.onDispose(tracker.dispose);
  return tracker;
});

final StreamProvider<LiveAreaState?> liveAreaStateProvider =
    StreamProvider<LiveAreaState?>((Ref ref) async* {
  final LiveAreaTracker tracker = await ref.watch(liveAreaTrackerProvider.future);
  yield tracker.state;
  await for (final LiveAreaState? state in tracker.changes) {
    yield state;
  }
});

final Provider<void> liveAreaControllerProvider = Provider<void>((Ref ref) {
  final LocationHub hub = ref.watch(locationHubProvider);
  StreamSubscription<dynamic>? sub;
  ref.listen<AsyncValue<LiveAreaTracker>>(liveAreaTrackerProvider, (prev, next) async {
    final LiveAreaTracker? tracker = next.value;
    if (tracker == null) return;
    await sub?.cancel();
    sub = hub.positions.listen((dynamic position) async {
      final List<Place> places = ref.read(placesProvider).value ?? const <Place>[];
      try {
        await tracker.handlePosition(
          latitude: (position.latitude as num).toDouble(),
          longitude: (position.longitude as num).toDouble(),
          places: places,
          locale: WidgetsBinding.instance.platformDispatcher.locale.languageCode,
        );
      } catch (e, st) {
        AppLogger.log(
          category: 'LIVE_AREA',
          message: 'Live area update failed',
          level: LogLevel.warning,
          error: e,
          stackTrace: st,
        );
      }
    });
  }, fireImmediately: true);
  ref.onDispose(() {
    sub?.cancel();
  });
});

/// Current weather payload from Open-Meteo for a coordinate/language key.
/// The record key is value-equal, so the same location/language reuses one request.
final weatherPayloadProvider = FutureProvider.family<
    WeatherPayload?, ({double lat, double lon, String language})>(
  (Ref ref, ({double lat, double lon, String language}) args) async {
    try {
      return await fetchAllWeather(
        lat: args.lat,
        lon: args.lon,
        language: args.language,
      );
    } catch (e, st) {
      AppLogger.log(
        category: 'WEATHER',
        message: 'Open-Meteo fetch failed',
        level: LogLevel.warning,
        error: e,
        stackTrace: st,
      );
      return null;
    }
  },
);

// ---------------------------------------------------------------------------
// Motion history (route timeline & map)
// ---------------------------------------------------------------------------

/// The calendar day whose Motion history is on screen, normalised to local
/// midnight (the same key the daily summaries are stored under).
final NotifierProvider<SelectedDateController, DateTime> selectedDateProvider =
    NotifierProvider<SelectedDateController, DateTime>(
      SelectedDateController.new,
    );

/// Owns the date shown by the Motion history screen: Today, Yesterday, the
/// arrows, or a day picked from the calendar.
///
/// Selecting a future day is clamped to today — the history has nothing to show
/// there, and a "day after tomorrow" state would be unreachable from the
/// calendar picker too.
class SelectedDateController extends Notifier<DateTime> {
  @override
  DateTime build() => DailyGpsSummary.dayOf(DateTime.now());

  /// Shows [day] (clamped to today).
  void select(DateTime day) {
    final DateTime today = DailyGpsSummary.dayOf(DateTime.now());
    final DateTime normalised = DailyGpsSummary.dayOf(day);
    state = normalised.isAfter(today) ? today : normalised;
  }

  /// Steps [days] calendar days back (negative) or forward (positive).
  ///
  /// A 24-hour subtraction would land at 23:00/01:00 on a DST transition day
  /// and select the wrong `yyyy-MM-dd` key.
  void shiftDays(int days) =>
      select(DateTime(state.year, state.month, state.day + days));

  /// Jumps back to today.
  void today() => select(DateTime.now());
}

/// Which presentation of the selected day is showing.
enum MotionHistoryViewMode { timeline, map }

/// Timeline ⇄ map toggle for the Motion history screen.
///
/// The toggle is the only view state: both surfaces render the *same*
/// [motionHistoryProvider] result, so switching modes can never disagree about
/// what happened that day.
final NotifierProvider<MotionHistoryViewModeController, MotionHistoryViewMode>
motionHistoryViewModeProvider =
    NotifierProvider<MotionHistoryViewModeController, MotionHistoryViewMode>(
      MotionHistoryViewModeController.new,
    );

/// Owns [MotionHistoryViewMode]; defaults to the timeline.
class MotionHistoryViewModeController extends Notifier<MotionHistoryViewMode> {
  @override
  MotionHistoryViewMode build() => MotionHistoryViewMode.timeline;

  void select(MotionHistoryViewMode mode) => state = mode;

  /// Flips between the two presentations.
  void toggle() => state = state == MotionHistoryViewMode.timeline
      ? MotionHistoryViewMode.map
      : MotionHistoryViewMode.timeline;
}

/// The fixes recorded for [day], ready for classification.
///
/// Reads the day straight from the `auto_motion_box` summary and watches
/// [autoMotionFixesProvider] so today's list grows with every accepted fix.
///
/// A day recorded **before** per-fix speeds were stored only has the smoothed
/// route: those vertices are lifted back into [TrackPoint]s (no speed, no
/// accuracy, no steps) and the classifier derives speed from consecutive
/// fixes. History stays browsable across the upgrade — nothing is migrated and
/// nothing is lost.
final ProviderFamily<List<TrackPoint>, DateTime> rawTrackPointsForDayProvider =
    Provider.family<List<TrackPoint>, DateTime>((Ref ref, DateTime day) {
      ref.watch(autoMotionFixesProvider);
      final DailyGpsSummary? summary = ref
          .watch(autoMotionDataSourceProvider)
          .summaryFor(DailyGpsSummary.dayOf(day));
      final List<TrackPoint>? stored = summary?.trackPoints;
      if (stored != null && stored.isNotEmpty) return stored;
      return <TrackPoint>[
        for (final RoutePoint point in summary?.path ?? const <RoutePoint>[])
          TrackPoint.fromRoutePoint(point),
      ];
    });

/// The selected day's raw fixes. A thin alias over
/// [rawTrackPointsForDayProvider], kept as its own provider so a widget test can
/// override one day of fixes without standing up a Hive box.
final Provider<List<TrackPoint>> rawDailyTrackPointsProvider =
    Provider<List<TrackPoint>>(
      (Ref ref) => ref.watch(
        rawTrackPointsForDayProvider(ref.watch(selectedDateProvider)),
      ),
    );

/// The tracker's persisted summary for [day], or `null` when nothing was
/// recorded.
///
/// A provider of its own because the classified summary's fallback is an
/// explicit dependency: a widget test that builds a day from synthetic fixes
/// overrides this with `null` instead of standing up a Hive box
/// (AGENT_SKILLS §1.2), and nothing has to guess whether storage exists.
final ProviderFamily<DailyGpsSummary?, DateTime> dailyGpsRecordForDayProvider =
    Provider.family<DailyGpsSummary?, DateTime>((Ref ref, DateTime day) {
      return ref
          .watch(autoMotionDataSourceProvider)
          .summaryFor(DailyGpsSummary.dayOf(day));
    });

/// Classifies one day, preferring the fixes over the persisted totals.
///
/// The segments and the four counters are produced together, so the timeline
/// and the header can never disagree. Only when the day's fixes are gone —
/// nothing stored, or nothing that survives the accuracy filter — does the
/// summary fall back to the counters the tracker persisted
/// (`DailyGpsSummary.walk_km` / `run_km` / `vehicle_km` / `step_count`), because
/// then they are the only evidence of that day left.
DailyMotionSummary _motionSummaryOf({
  required DateTime day,
  required List<TrackPoint> points,
  required DailyGpsSummary? record,
}) {
  final DailyMotionSummary classified = const MotionClassifierService()
      .classify(date: day, points: points);
  if (!classified.isEmpty || record == null) return classified;
  return DailyMotionSummary.fromRecord(record);
}

/// The selected day, classified into trips/stopovers/walks plus its totals.
///
/// Pure derivation from [rawDailyTrackPointsProvider] — no Hive key, no
/// persistence: `TripSegment` and `DailyMotionSummary` exist only in memory.
final Provider<DailyMotionSummary> dailyMotionSummaryProvider =
    Provider<DailyMotionSummary>((Ref ref) {
      final DateTime day = ref.watch(selectedDateProvider);
      return _motionSummaryOf(
        day: day,
        points: ref.watch(rawDailyTrackPointsProvider),
        record: ref.watch(dailyGpsRecordForDayProvider(day)),
      );
    });

/// Any day's classified summary, keyed by the day.
///
/// Smart Insights reads `dailyMotionSummaryForDayProvider(today)` rather than
/// [dailyMotionSummaryProvider], so browsing yesterday's route can never make
/// the home card report yesterday's numbers as today's.
final ProviderFamily<DailyMotionSummary, DateTime>
dailyMotionSummaryForDayProvider =
    Provider.family<DailyMotionSummary, DateTime>((Ref ref, DateTime day) {
      final DateTime normalized = DailyGpsSummary.dayOf(day);
      return _motionSummaryOf(
        day: normalized,
        points: ref.watch(rawTrackPointsForDayProvider(normalized)),
        record: ref.watch(dailyGpsRecordForDayProvider(normalized)),
      );
    });

/// The selected day's classified segments, in chronological order — the single
/// source both the timeline cards and the route map render.
final Provider<List<TripSegment>> motionHistoryProvider =
    Provider<List<TripSegment>>(
      (Ref ref) => ref.watch(dailyMotionSummaryProvider).segments,
    );

/// Resolved place names for the selected day's stopovers, keyed by the
/// stopover's start time (unique within a day, and stable across rebuilds).
///
/// Reuses the dashboard's session-scoped [MilestoneNameResolver], so a place
/// that is both a route milestone and a stopover is geocoded once. A missing
/// key — offline, no geocoder, not answered yet — means the card shows the
/// localized "Stopover" label instead; names upgrade in place when they land.
///
/// In-memory only: the resolver caches names for the session, so naming a stop
/// adds no Hive key and no schema.
final NotifierProvider<StopoverNames, Map<DateTime, String?>>
stopoverNamesProvider = NotifierProvider<StopoverNames, Map<DateTime, String?>>(
  StopoverNames.new,
);

/// Fills [stopoverNamesProvider] from [MilestoneNameResolver] and kicks off the
/// lookups that are still missing (deduplicated, serialised, best-effort).
class StopoverNames extends Notifier<Map<DateTime, String?>> {
  @override
  Map<DateTime, String?> build() {
    final MilestoneNameResolver resolver = ref.read(
      milestoneNameResolverProvider,
    );
    final List<_StopoverSeed> seeds = _seedsOf(
      ref.watch(motionHistoryProvider),
    );
    final Map<DateTime, String?> known = _namesOf(resolver, seeds);
    final List<RouteMilestone> missing = <RouteMilestone>[
      for (final _StopoverSeed seed in seeds)
        if (!known.containsKey(seed.start)) seed.milestone,
    ];
    if (missing.isNotEmpty) {
      unawaited(
        resolver.resolve(missing).then((_) {
          if (!ref.mounted) return;
          // Re-read the *current* segments: the day may have grown while the
          // geocoder was answering.
          state = _namesOf(resolver, _seedsOf(ref.read(motionHistoryProvider)));
        }),
      );
    }
    return known;
  }

  /// The parked segments that deserve a name, one per stopover.
  List<_StopoverSeed> _seedsOf(List<TripSegment> segments) => <_StopoverSeed>[
    for (final TripSegment segment in segments)
      if (segment.type == MotionType.stationary && segment.points.isNotEmpty)
        _StopoverSeed.of(segment),
  ];

  /// The names the resolver already knows, keyed by stopover start time.
  Map<DateTime, String?> _namesOf(
    MilestoneNameResolver resolver,
    List<_StopoverSeed> seeds,
  ) {
    final Map<String, String?> cached = resolver.cached(<RouteMilestone>[
      for (final _StopoverSeed seed in seeds) seed.milestone,
    ]);
    return <DateTime, String?>{
      for (final _StopoverSeed seed in seeds)
        if (cached.containsKey(seed.milestone.coordinateKey))
          seed.start: cached[seed.milestone.coordinateKey],
    };
  }
}

/// A stopover's milestone-shaped coordinate: the centroid of its fixes, which
/// is exactly where the map drops its pin.
class _StopoverSeed {
  const _StopoverSeed({required this.start, required this.milestone});

  factory _StopoverSeed.of(TripSegment segment) {
    double sumLat = 0;
    double sumLon = 0;
    for (final TrackPoint point in segment.points) {
      sumLat += point.latitude;
      sumLon += point.longitude;
    }
    final int count = segment.points.length;
    return _StopoverSeed(
      start: segment.startTime,
      milestone: RouteMilestone(
        kind: RouteMilestoneKind.stop,
        at: segment.startTime,
        latitude: sumLat / count,
        longitude: sumLon / count,
      ),
    );
  }

  final DateTime start;
  final RouteMilestone milestone;
}
