/// Where the app should start, decided purely from local state.
///
/// This is the "Remember Device" redirect: it runs before any network call, so
/// an offline cold start with an expired access token still lands on the
/// cockpit. Only an explicit sign-out or Global Data Reset can remove the
/// persisted session that produces [StartupDestination.cockpit].
enum StartupDestination { welcome, home, cockpit }

/// Resolves the startup screen.
///
/// * A persisted session wins over everything: the user already signed in on
///   this device, so they are never asked again.
/// * Without a session, the welcome/auth gate is shown after a reset or on a
///   first run; otherwise the app opens on the home screen.
StartupDestination resolveStartupDestination({
  required bool hasPersistedSession,
  required bool firstLaunch,
  required bool automotionAvailable,
}) {
  if (hasPersistedSession) {
    return automotionAvailable
        ? StartupDestination.cockpit
        : StartupDestination.home;
  }
  return firstLaunch ? StartupDestination.welcome : StartupDestination.home;
}
