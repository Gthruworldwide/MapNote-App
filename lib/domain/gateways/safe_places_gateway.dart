import '../../src/data/models/place.dart' show Place;
import 'masked_place.dart' show MaskedPlace;

/// `SafePlacesGateway` — the single, enforced gateway for all place reads.
///
/// Every feature (Search, Shortcuts, AI Suggestions, Map, AutoMotion) must
/// obtain place data through this gateway rather than querying
/// `PlacesRepository` or Hive/SQLite directly.  The gateway observes the
/// vault/device lock state and automatically strips locked places from any
/// outward‑facing result.
///
/// The gateway also exposes [MaskedPlace] — a DTO that never contains
/// coordinates, notes, addresses, or any sensitive metadata.  Only the place
/// id and a displayable label are ever emitted.
abstract class SafePlacesGateway {
  /// Stream of places suitable for UI display, already filtered for lock
  /// state. Emits a fresh list whenever the vault/device lock changes or
  /// new places are added/removed.
  Stream<List<MaskedPlace>> get displayPlaces;

  /// Returns the [MaskedPlace] for [placeId], or `null` if the place does not
  /// exist or is locked and the current user session is not biometrically
  /// verified.
  Future<MaskedPlace?> getMaskedPlace(String placeId);

  /// Returns raw [Place] if the caller has biometric/device credentials and
  /// the device is not locked; otherwise returns `null`.  This is intended for
  /// internal use by features that have a legitimate need (e.g. map rendering)
  /// and have passed a lock check.
  Future<Place?> getRawPlace(String placeId);

  /// Fired whenever the lock state changes.  Listeners should reevaluate any
  /// in‑memory caches or search indices immediately.
  Stream<bool> get vaultLockChanged;
}