/// Unified location-readiness state used by `Location & Tracking`, `Preferences`,
/// and any screen that needs to know whether the user can receive location
/// updates.
///
/// Distinguishes three conditions so the UI can show the right affordance:
///
/// * `permissionGranted` — the user has granted `ACTIVITY_RECOGNITION` and
///   location permissions, and the GPS fix is fresh enough.
/// * `permissionDenied` — the user has explicitly denied the permission(s);
///   the UI should show a persistent explain‑affordance and a settings link.
/// * `gpsDisabled` — the permissions are granted but the GPS radio is turned
///   off in the system settings; the UI should prompt the user to enable it.
enum LocationReadinessState {
  /// Permissions are granted and the GPS is enabled / has a recent fix.
  permissionGranted,

  /// The user has denied the relevant permission(s).
  permissionDenied,

  /// Permissions are granted but the GPS radio is off in system settings.
  gpsDisabled,
}