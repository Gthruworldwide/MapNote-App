/// Unified authentication state consumed by all UI screens (`Account`,
/// `Location & Tracking`, `Preferences`).  Screens must not read the raw auth
/// provider directly; they must subscribe to [AuthSessionState] which
/// normalises the signal and enforces lock‑state masking.
enum AuthSessionState {
  /// The user is signed in and the session is active (vault may be open).
  authenticated,

  /// The user is signed out or the session has expired (vault is locked).
  signedOut,

  /// The user has not yet completed sign‑in (e.g. on first launch or after a
  /// full logout).  The vault is closed.
  unauthenticated,

  /// Biometric verification is required to re‑open the vault.  The underlying
  /// session may still be valid but the user must confirm their identity.
  biometricRequired,
}