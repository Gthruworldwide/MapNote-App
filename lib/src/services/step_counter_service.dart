/// Single source of truth for body-movement / step counting.
///
/// Owns the hardware pedometer feed, Android activity-recognition permission
/// request, and the absolute-counter to per-fix delta adapter used by daily
/// trackers. Nothing here touches network, identity, or location.
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:pedometer/pedometer.dart';

/// Opens a fresh stream of **absolute** step counts — steps since the device
/// booted — from the hardware pedometer.
///
/// A factory, not a stream: the OS sensor is registered when the stream is
/// listened to and released when it is cancelled, so re-opening the feed (see
/// [StepCounterService.refresh]) has to ask for a new one.
typedef StepCountSource = Stream<int> Function();

/// Requests the runtime permission needed by the hardware step counter.
///
/// Returns `true` when granted/already granted/not required; `false` when
/// denied or unavailable. Must never throw.
typedef ActivityRecognitionPermissionRequester = Future<bool> Function();

/// Whether the `pedometer` plugin can work on this platform at all.
///
/// `false` on desktop, web and in the unit-test VM, where the plugin has no
/// implementation and listening would raise `MissingPluginException`. Callers
/// read it as "no pedometer on this device", never as an error.
bool get isPedometerSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// The plugin's step feed, mapped to the absolute step count since boot.
///
/// Exposed separately so tests can drive it through a mocked `step_count`
/// event channel without pretending to be a phone.
Stream<int> pedometerStepCounts() =>
    Pedometer.stepCountStream.map((StepCount event) => event.steps);

/// Factory for [StepCounterService]'s `stepCounts` source: a fresh stream of
/// absolute step counts (steps since boot) from the hardware pedometer.
///
/// Silent rather than throwing when the platform has no pedometer: an empty
/// stream is exactly the "no sensor" answer [StepCounterService] documents, so
/// the classifier falls back to GPS-speed bands instead of tracking failing.
Stream<int> hardwareStepCount() {
  if (!isPedometerSupported) return const Stream<int>.empty();
  return pedometerStepCounts();
}

/// Default method-channel permission request for Android `ACTIVITY_RECOGNITION`.
///
/// The native side resolves true on Android < Q, when already granted, or after
/// the user grants permission. Any failure is treated as not granted.
Future<bool> requestActivityRecognitionPermission({
  MethodChannel channel = const MethodChannel(
    'com.routenote.routenote/tracking',
  ),
}) async {
  if (kIsWeb || !Platform.isAndroid) return true;
  try {
    final bool? granted = await channel
        .invokeMethod<bool>('requestActivityRecognitionPermission')
        .timeout(const Duration(seconds: 25));
    return granted ?? false;
  } on MissingPluginException {
    return false;
  } catch (_) {
    return false;
  }
}

/// Turns the OS's absolute step counter into per-fix step increments.
///
/// The hardware counter is a **monotonic absolute** number — steps since the
/// device booted — and it only emits when the value changes. Trackers need
/// "how many steps were taken between this fix and the previous one".
///
/// Contract:
/// * [drain] returns the steps accumulated since the previous call.
/// * It returns **`null`** while no sample has arrived, meaning "no usable
///   pedometer / permission denied / unsupported device"; callers fall back to
///   GPS-speed classification.
/// * It returns **`0`** once a sample exists but no step was taken — a
///   *measurement*, not absence of one.
/// * [start] baselines on first sample so steps before a session are never
///   attributed to that session (app restart/reset safe).
/// * [refresh] re-opens the feed after a permission grant without losing the
///   baseline.
/// * [increments] publishes every positive delta as it happens, so a listener
///   (the daily engine) can keep today's step total live even while walking
///   indoors and no GPS fix is accepted.
class StepCounterService {
  StepCounterService({
    StepCountSource? stepCounts,
    ActivityRecognitionPermissionRequester? requestPermission,
  }) : _stepCounts = stepCounts ?? hardwareStepCount,
       _requestPermission =
           requestPermission ?? requestActivityRecognitionPermission;

  final StepCountSource _stepCounts;
  final ActivityRecognitionPermissionRequester _requestPermission;

  StreamSubscription<int>? _subscription;
  bool _running = false;
  bool _disposed = false;

  bool _hasSample = false;
  int _lastRaw = 0;
  int _pending = 0;
  int _total = 0;

  /// Positive step deltas as the hardware reports them.
  ///
  /// A counter reset emits nothing, so a listener accumulates exactly the steps
  /// the device measured. [StepCounterService.dispose] closes it.
  final StreamController<int> _increments =
      StreamController<int>.broadcast();

  /// Every positive step delta, in the order the hardware reported it.
  ///
  /// This is the live companion to [drain]: the engine subscribes to it so
  /// steps taken **between** accepted fixes — indoors, where the filtered
  /// position stream may stay silent for hours — still reach today's counter.
  Stream<int> get increments => _increments.stream;

  /// Whether the service currently holds the hardware feed open.
  bool get isRunning => _running;

  /// Whether the device has actually delivered a step sample this session.
  bool get hasSensor => _hasSample;

  /// Steps taken since [start], including ones not yet drained.
  int get totalSteps => _total;

  /// Steps accumulated since the previous drain.
  ///
  /// `null` when no sample has arrived yet (no usable pedometer); otherwise the
  /// increment, which may legitimately be `0`.
  int? drain() {
    if (!_hasSample) return null;
    final int steps = _pending;
    _pending = 0;
    return steps;
  }

  /// Subscribes to the hardware feed. Idempotent.
  ///
  /// Requests activity-recognition permission best-effort before subscribing.
  /// Permission denial/failure never throws; the service remains in GPS-fallback
  /// mode (`drain() == null`) until a sample arrives.
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _hasSample = false;
    _lastRaw = 0;
    _pending = 0;
    _total = 0;
    await _requestPermissionSafely();
    if (!_running || _disposed) return;
    _subscribe();
  }

  /// Re-opens the hardware feed after OS permission changes.
  ///
  /// A no-op unless running and still waiting for the first sample, so calling
  /// it on tracking sync is cheap once the pedometer is already reporting.
  Future<void> refresh() async {
    if (!_running || _hasSample || _disposed) return;
    final bool granted = await _requestPermissionSafely();
    if (!_running || _hasSample || _disposed) return;
    if (!granted) return;
    await _cancel();
    _subscribe();
  }

  /// Cancels the subscription and releases the sensor. Idempotent.
  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    await _cancel();
  }

  /// Releases everything; unusable afterwards.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
    if (!_increments.isClosed) await _increments.close();
  }

  Future<bool> _requestPermissionSafely() async {
    try {
      return await _requestPermission();
    } catch (_) {
      return false;
    }
  }

  void _subscribe() {
    try {
      _subscription = _stepCounts().listen(
        _onSample,
        onError: (Object _) {
          // No sensor / permission refused / plugin absent: stay silent so
          // classifier falls back to GPS speed. `hasSensor` stays false.
        },
      );
    } catch (_) {
      // A source that throws synchronously is the same "no pedometer" answer.
    }
  }

  Future<void> _cancel() async {
    final StreamSubscription<int>? subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  void _onSample(int raw) {
    if (!_hasSample) {
      // The first event is the boot baseline: never attributed to this session.
      _hasSample = true;
      _lastRaw = raw;
      return;
    }
    if (raw < _lastRaw) {
      // Counter reset (reboot mid-session): rebase, never report negative.
      _lastRaw = raw;
      return;
    }
    final int delta = raw - _lastRaw;
    if (delta <= 0) return;
    _lastRaw = raw;
    _pending += delta;
    _total += delta;
    if (!_increments.isClosed) {
      // Live delta: this is what lets the engine count steps with no fix.
      _increments.add(delta);
    }
  }
}

/// Backward-compatible alias used by existing callers/tests while migrating.
@Deprecated('Use StepCounterService')
typedef StepMeter = StepCounterService;
