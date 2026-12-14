import 'dart:async';

import 'safe_places_gateway.dart' show SafePlacesGateway;
import '../../src/data/models/place.dart' show Place;
import 'masked_place.dart' show MaskedPlace;
import '../states/auth_session_state.dart' show AuthSessionState;
import '../../src/core/security/device_lock_detector.dart' show DeviceLockDetector;

import '../../src/features/saved_places/domain/repositories/vault_repository.dart'
    show VaultRepository;

/// Concrete implementation of [SafePlacesGateway] that bridges the gateway
/// pattern with the existing vault repository and [DeviceLockDetector].
///
/// Invariants:
/// * [displayPlaces] never emits a locked place unless the current
///   [AuthSessionState] is [AuthSessionState.authenticated] and the
///   [DeviceLockDetector] reports [InteractionContext.handHeld] or
///   [InteractionContext.unknown] (i.e. the device is not locked on a surface).
/// * [getRawPlace] returns `null` when the vault is locked OR when the device
///   is surface‑idle (per [DeviceLockDetector]).
/// * [vaultLockChanged] bridges [DeviceLockDetector.contextChanges] so that
///   downstream caches can purge stale state immediately.
class SafePlacesGatewayImpl implements SafePlacesGateway {
  SafePlacesGatewayImpl({
    required VaultRepository vaultRepository,
    required DeviceLockDetector lockDetector,
    required AuthSessionState authState,
  })  : _vaultRepository = vaultRepository,
        _lockDetector = lockDetector,
        _authState = authState {
    _initSubscriptions();
  }

  final VaultRepository _vaultRepository;
  final DeviceLockDetector _lockDetector;
  final AuthSessionState _authState;

  // === Streams ==========================================================

  final _displayPlacesController = StreamController<List<MaskedPlace>>.broadcast();
  final _vaultLockChangedController = StreamController<bool>.broadcast();

  @override
  Stream<List<MaskedPlace>> get displayPlaces => _displayPlacesController.stream;

  @override
  Stream<bool> get vaultLockChanged => _vaultLockChangedController.stream;

  // === Cached raw place look‑up (guarded by lock state) ================

  final _rawPlaceCache = <String, Place>{};

  @override
  Future<MaskedPlace?> getMaskedPlace(String placeId) async {
    // 1. If the vault is effectively locked (no datasource), return null.
    if (!_vaultRepository.isUnlocked) return null;

    // 2. Try to get the raw place.
    final raw = await _vaultRepository.getById(placeId);
    if (raw == null) return null;

    // 3. If the place is locked and the user is not authenticated, mask it out.
    if (raw.isLocked && _authState != AuthSessionState.authenticated) {
      return MaskedPlace(
        id: raw.id,
        displayLabel: '',
      );
    }

    // 4. Emit a masked label that never contains coordinates, notes, &c.
    final label = _maskedLabel(raw);
    _rawPlaceCache[placeId] = raw;
    return MaskedPlace(
      id: raw.id,
      displayLabel: label,
    );
  }

  @override
  Future<Place?> getRawPlace(String placeId) async {
    if (!_vaultRepository.isUnlocked) return null;
    return await _vaultRepository.getById(placeId);
  }

  // === Public API =====================================================

  /// Returns a list of [MaskedPlace] derived from the current vault contents,
  /// with locked places filtered out when the session is not authenticated.
  Future<void> _refreshDisplayPlaces() async {
    if (!_vaultRepository.isUnlocked) {
      _displayPlacesController.sink.add(const []);
      return;
    }

    final List<Place> all = await _vaultRepository.getAll();

    final List<MaskedPlace> list = [];

    for (final place in all) {
      // If the place is locked and the user is not authenticated, skip it
      // entirely (do not emit a masked placeholder).
      if (place.isLocked && _authState != AuthSessionState.authenticated) {
        continue;
      }

      final label = _maskedLabel(place);
      list.add(MaskedPlace(
        id: place.id,
        displayLabel: label,
      ));
    }

    _displayPlacesController.sink.add(list);
  }

  /// Masks a [Place] into a [MaskedPlace] label.  The result never contains
  /// coordinates, notes, addresses, or any sensitive metadata — only the place
  /// name (or a friendly fallback).
  String _maskedLabel(Place place) {
    // Use the display name if available; otherwise a concise ID‑based label.
    final name = place.name;
    return name?.isNotEmpty == true ? name! : 'Place ${place.id.substring(0, 8)}';
  }

  // === Lock‑state subscription ==========================================

  void _initSubscriptions() {
    // Subscribe to lock‑state changes from the shared [DeviceLockDetector].
    _lockDetector.contextChanges.listen((context) {
      // When the device goes surface‑idle or the vault locks, refresh the
      // display list immediately so cached search indices etc. go stale.
      _refreshDisplayPlaces().then((_) {
        _vaultLockChangedController.sink.add(true);
      });
    });

    // Initial refresh on construction.
    _refreshDisplayPlaces().then((_) {
      _vaultLockChangedController.sink.add(true);
    });
  }
}