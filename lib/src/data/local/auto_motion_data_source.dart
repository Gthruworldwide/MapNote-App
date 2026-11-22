import 'package:hive_ce/hive.dart';

import '../../services/motion_tuning.dart';
import '../models/daily_gps_summary.dart';
import 'daily_track_store.dart';

/// Aggregated totals across a window of days.
class AutoMotionAggregates {
  const AutoMotionAggregates({
    required this.totalKm,
    this.gpsOnlyKm = 0,
    required this.maxSpeedKmh,
    required this.walkKm,
    required this.runKm,
    required this.vehicleKm,
    required this.walkDurationSeconds,
    required this.runDurationSeconds,
    required this.vehicleDurationSeconds,
    required this.days,
  });

  /// Mode-attributed distance: always exactly `walkKm + runKm + vehicleKm`.
  final double totalKm;

  /// Raw GPS distance that no mode could claim (legacy or unclassified days).
  /// Kept separate so the headline total stays consistent with the breakdown
  /// without silently discarding evidence.
  final double gpsOnlyKm;
  final double maxSpeedKmh;
  final double walkKm;
  final double runKm;
  final double vehicleKm;
  final int walkDurationSeconds;
  final int runDurationSeconds;
  final int vehicleDurationSeconds;
  final int days;

  double get totalModeKm => walkKm + runKm + vehicleKm;

  int get totalModeDurationSeconds =>
      walkDurationSeconds + runDurationSeconds + vehicleDurationSeconds;
}

/// Persists AutoMotion's daily metrics.
///
/// Each calendar day is stored under its `YYYY-MM-DD` key in the dedicated
/// `auto_motion_box` Hive box (see [AppConfig.autoMotionBoxName]), so reading a
/// specific day is a simple lookup. Writes are flushed so a tracked day is
/// never lost on a sudden kill.
class AutoMotionDataSource implements DailyTrackStore {
  AutoMotionDataSource(this._box);

  final Box<dynamic> _box;

  /// The stored metrics for [day], or null when nothing was recorded that day.
  @override
  DailyGpsSummary? summaryFor(DateTime day) {
    final String key = DailyGpsSummary.dayKey(day);
    return _readKeyed(key, DailyGpsSummary.parseDayKey(key));
  }

  @override
  Future<void> save(DailyGpsSummary summary) async {
    await _box.put(DailyGpsSummary.dayKey(summary.date), summary.toMap());
    await _box.flush();
  }

  /// Every stored day, newest first (ready for future AutoMotion reports).
  List<DailyGpsSummary> all() {
    final List<DailyGpsSummary> summaries = <DailyGpsSummary>[];
    for (final Object? key in _box.keys) {
      if (key is! String) continue;
      final DateTime? keyDay = DailyGpsSummary.parseDayKey(key);
      if (keyDay == null) continue;
      final DailyGpsSummary? summary = _readKeyed(key, keyDay);
      if (summary != null && hasEvidence(summary)) summaries.add(summary);
    }
    summaries.sort(
      (DailyGpsSummary a, DailyGpsSummary b) => b.date.compareTo(a.date),
    );
    return summaries;
  }

  /// Reads one record only when its key is valid and its stored date agrees.
  ///
  /// Using the key as the missing-date fallback (rather than `DateTime.now()`)
  /// stops a corrupt row from piling onto today and changing the live totals.
  DailyGpsSummary? _readKeyed(String key, DateTime? keyDay) {
    if (keyDay == null) return null;
    final Object? raw = _box.get(key);
    if (raw is! Map) return null;
    final DailyGpsSummary summary = DailyGpsSummary.fromMap(
      Map<String, dynamic>.from(raw),
      fallbackDate: keyDay,
    );
    // A genuine record's `date` field is authoritative when present; a disagree-
    // ment means the row was written under the wrong key, so skip it rather than
    // letting all() and aggregates() attribute the same data to different days.
    if (summary.date != keyDay) return null;
    return summary;
  }

  /// Aggregates the last [days] days ending at [endDate] (inclusive).
  /// Computed strictly in RAM from the Hive store (auto_motion_box).
  AutoMotionAggregates aggregates({int days = 7, DateTime? endDate}) {
    if (days <= 0) {
      return const AutoMotionAggregates(
        totalKm: 0,
        gpsOnlyKm: 0,
        maxSpeedKmh: 0,
        walkKm: 0,
        runKm: 0,
        vehicleKm: 0,
        walkDurationSeconds: 0,
        runDurationSeconds: 0,
        vehicleDurationSeconds: 0,
        days: 0,
      );
    }
    final DateTime end = DailyGpsSummary.dayOf(endDate ?? DateTime.now());
    double totalKm = 0;
    double gpsOnlyKm = 0;
    double maxSpeedKmh = 0;
    double walkKm = 0;
    double runKm = 0;
    double vehicleKm = 0;
    int walkDurationSeconds = 0;
    int runDurationSeconds = 0;
    int vehicleDurationSeconds = 0;
    int counted = 0;

    // Calendar-day arithmetic, not `subtract(Duration(days: …))`: a 24 h
    // subtraction crosses a DST boundary at local midnight and can produce a
    // 23:00/01:00 timestamp that no longer matches the stored day key.
    for (int i = 0; i < days; i++) {
      final DateTime day = DailyGpsSummary.dayOf(
        DateTime(end.year, end.month, end.day - i),
      );
      final DailyGpsSummary? summary = summaryFor(day);
      if (summary == null || !hasEvidence(summary)) continue;
      counted++;
      totalKm += summary.totalModeKm;
      gpsOnlyKm += (summary.totalKm - summary.totalModeKm).clamp(
        0,
        double.infinity,
      );
      if (summary.maxSpeedKmh > maxSpeedKmh) {
        maxSpeedKmh = summary.maxSpeedKmh;
      }
      walkKm += summary.walkKm;
      runKm += summary.runKm;
      vehicleKm += summary.vehicleKm;
      walkDurationSeconds += summary.walkDurationSeconds;
      runDurationSeconds += summary.runDurationSeconds;
      vehicleDurationSeconds += summary.vehicleDurationSeconds;
    }

    return AutoMotionAggregates(
      totalKm: totalKm,
      gpsOnlyKm: gpsOnlyKm,
      maxSpeedKmh: maxSpeedKmh,
      walkKm: walkKm,
      runKm: runKm,
      vehicleKm: vehicleKm,
      walkDurationSeconds: walkDurationSeconds,
      runDurationSeconds: runDurationSeconds,
      vehicleDurationSeconds: vehicleDurationSeconds,
      days: counted,
    );
  }

  /// An empty all-zero record is not a "recorded day". Public so the history
  /// UI and the aggregate windows use the same definition.
  static bool hasEvidence(DailyGpsSummary summary) =>
      summary.totalKm > 0 ||
      summary.stepCount > 0 ||
      summary.totalModeKm > 0 ||
      summary.totalModeDurationSeconds > 0;

  /// 7-day aggregates, over the window declared by [MotionHistoryWindow].
  AutoMotionAggregates last7Days({DateTime? endDate}) =>
      aggregates(days: MotionHistoryWindow.days7, endDate: endDate);

  /// 30-day aggregates, over the window declared by [MotionHistoryWindow].
  AutoMotionAggregates last30Days({DateTime? endDate}) =>
      aggregates(days: MotionHistoryWindow.days30, endDate: endDate);
}
