import 'package:hive_ce/hive.dart';

/// Thin wrapper around the opened Hive boxes so the rest of the app does not
/// depend on Hive's static API directly.
class HiveDatabase {
  HiveDatabase({
    required this.placesBox,
    required this.settingsBox,
    Box<dynamic>? gpsDailyBox,
    Box<dynamic>? autoMotionBox,
    Box<dynamic>? roadHazardsBox,
    Box<dynamic>? roadTilesBox,
    Box<dynamic>? pendingHazardReportsBox,
  })  : gpsDailyBox = gpsDailyBox ?? settingsBox,
       autoMotionBox = autoMotionBox ?? settingsBox,
       roadHazardsBox = roadHazardsBox ?? settingsBox,
       roadTilesBox = roadTilesBox ?? settingsBox,
       pendingHazardReportsBox = pendingHazardReportsBox ?? settingsBox;

  /// Box keyed by place id, values are JSON-compatible maps.
  final Box<dynamic> placesBox;

  /// Small box for app preferences (locale, last sync timestamp, ...).
  final Box<dynamic> settingsBox;

  /// Per-day GPS tracking summaries. `main()` passes a dedicated box; other
  /// constructors (background isolate, tests) fall back to the settings box so
  /// nothing extra needs to be opened.
  final Box<dynamic> gpsDailyBox;

  /// Per-day AutoMotion metrics, keyed `YYYY-MM-DD`. `main()` passes the
  /// dedicated `auto_motion_box`; other constructors fall back to the settings
  /// box so nothing extra needs to be opened.
  final Box<dynamic> autoMotionBox;

  /// Learned/OSM/manual road hazards, keyed by [RoadHazard.id]. Falls back to
  /// the settings box when no dedicated box was passed (tests/background).
  final Box<dynamic> roadHazardsBox;

  /// Cached Overpass grid tiles, keyed `(lat * 33).floor()_(lon * 33).floor()`.
  final Box<dynamic> roadTilesBox;

  /// Offline queue for hazard reports pending Supabase RPC sync.
  final Box<dynamic> pendingHazardReportsBox;
}