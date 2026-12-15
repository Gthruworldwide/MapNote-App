/// A snapshot of the user's motion state (walking, running, vehicle distance, steps).
///
/// Represents a day's measured motion summary converted into an immutable value
/// that the insight engine and Riverpod providers can consume without needing
/// a live Hive box or streaming dependencies.
class MotionSnapshot {
  /// Distance walked in kilometres.
  final double walkingKm;

  /// Distance run in kilometres.
  final double runningKm;

  /// Distance travelled by vehicle in kilometres.
  final double vehicleKm;

  /// Total step count.
  final int steps;

  /// An empty snapshot representing no recorded motion for the day.
  const MotionSnapshot.named({
    required this.walkingKm,
    required this.runningKm,
    required this.vehicleKm,
    required this.steps,
  });

  /// Creates a [MotionSnapshot] with the given distances and step count.
  const MotionSnapshot({
    this.walkingKm = 0.0,
    this.runningKm = 0.0,
    this.vehicleKm = 0.0,
    this.steps = 0,
  });

  /// Empty/none snapshot.
  static const MotionSnapshot none = MotionSnapshot.named(
    walkingKm: 0.0,
    runningKm: 0.0,
    vehicleKm: 0.0,
    steps: 0,
  );

  /// Total distance covered (walking + running + vehicle).
  double get totalKm => walkingKm + runningKm + vehicleKm;

  /// Whether this snapshot represents no recorded motion.
  bool get isEmpty => walkingKm == 0.0 && runningKm == 0.0 && vehicleKm == 0.0 && steps == 0;

  @override
  String toString() =>
      'MotionSnapshot(walking:$walkingKm running:$runningKm vehicle:$vehicleKm steps:$steps)';
}