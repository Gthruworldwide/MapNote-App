import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:routenote/src/core/theme/app_theme.dart';
import 'package:routenote/src/core/utils/date_formats.dart';
import 'package:routenote/src/core/utils/haptics.dart';
import 'package:routenote/src/core/utils/place_emoji_resolver.dart';
import 'package:routenote/src/core/utils/quick_note_formatter.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/models/station_manager.dart';
import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/domain/science/scientific_insight_engine.dart';
import 'package:routenote/src/features/admin/admin_approval_screen.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/lock_gate.dart';
import 'package:routenote/src/features/add_place/add_place_screen.dart';
import 'package:routenote/src/features/places/widgets/category_icon_badge.dart';
import 'package:routenote/src/features/places/widgets/category_picker_sheet.dart';
import 'package:routenote/src/features/places/widgets/vibe_chip_selector.dart';
import 'package:routenote/src/features/saved_places/domain/usecases/unlock_vault.dart';
import 'package:routenote/src/features/saved_places/presentation/providers/saved_places_providers.dart';
import 'package:routenote/src/features/home/widgets/nearby_stations_card.dart';
import 'package:routenote/src/features/place_detail/widgets/modern_contact_dialog.dart';
import 'package:routenote/src/features/place_detail/widgets/place_visit_history_card.dart';
import 'package:routenote/src/features/place_detail/widgets/route_preview_card.dart';
import 'package:routenote/src/services/daily_track_engine.dart';
import 'package:routenote/src/services/weather_service.dart';


/// Shows a saved location with navigation, copy, edit and delete actions.
class PlaceDetailScreen extends ConsumerWidget {
  const PlaceDetailScreen({super.key, required this.placeId});

  // Weather data is loaded via weatherPayloadProvider (Open-Meteo).

  final String placeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final List<Place>? places = ref.watch(placesProvider).value;

    // Resolve through a helper so `place` stays `final`:
    // Dart preserves a final's non-null promotion inside the edit callback below,
    // which a reassigned local would lose.
    final Place? place = _placeById(places);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.placeDetailsTitle),
        actions: [
          // Edit/Propose Update icon.
          if (place != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: l10n.editPlaceTitle,
              onPressed: () => _submitStationUpdate(context, ref, l10n, place),
            ),
        ],
      ),
      body: place == null
          ? _MissingPlace(l10n: l10n)
          : _buildBody(context, ref, l10n, place),
    );
  }

  /// Finds the place matching [placeId] in the loaded list, or null while the
  /// list is still loading / the id no longer exists.
  Place? _placeById(List<Place>? places) {
    if (places == null) return null;
    for (final Place candidate in places) {
      if (candidate.id == placeId) return candidate;
    }
    return null;
  }

  /// Builds the body of the place detail screen.
  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) {
    final ThemeData theme = Theme.of(context);
    final PlaceVisitStats visitStats = ref.watch(
      placeVisitStatsProvider((
        latitude: place.latitude,
        longitude: place.longitude,
      )),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        // Interactive, offline route preview: current position → saved place,
        // with the estimated distance. The primary Navigate action sits
        // directly below it.
        RoutePreviewCard(place: place),
        const SizedBox(height: 20),
        NearbyStationsCard(currentPlace: place),
        const SizedBox(height: 20),
        _buildModernContactsSection(context, ref, l10n, place),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _pickEmoji(context, ref, l10n, place),
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Center(
                          child: Text(
                            PlaceEmojiResolver.resolve(place),
                            style: const TextStyle(fontSize: 30),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        place.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                  ],
                ),
                if (place.notes.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    place.notes,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  l10n.createdAt(
                    formatDateTime(
                      place.timestamp,
                      Localizations.localeOf(context).toString(),
                    ),
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.pin_drop_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${l10n.latitude}: ${place.latitude.toStringAsFixed(6)} | ${l10n.longitude}: ${place.longitude.toStringAsFixed(6)} | ${l10n.plusCode}: ${place.plusCode}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.copyCoordinates,
                        onPressed: () => _copyCoordinates(context, l10n, place),
                        style: IconButton.styleFrom(
                          backgroundColor: theme.colorScheme.primary.withValues(
                            alpha: 0.10,
                          ),
                          foregroundColor: theme.colorScheme.primary,
                        ),
                        icon: const Icon(Icons.copy, size: 20),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // --- Weather summary card ---
        _WeatherSummaryCard(place: place),
        const SizedBox(height: 20),
        PlaceVisitHistoryCard(stats: visitStats),
        const SizedBox(height: 20),
        _CategoryAndVibeCard(place: place),
        const SizedBox(height: 16),
        _QuickEmojiNotesCard(place: place),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => _navigate(context, ref, l10n, place),
          icon: const Icon(Icons.directions),
          label: _PillLabel(text: l10n.navigate),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openInGoogleMaps(context, ref, l10n, place),
                icon: const Icon(Icons.map_outlined),
                label: _PillLabel(text: l10n.openInGoogleMaps),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openInWaze(context, ref, l10n, place),
                icon: const Icon(Icons.near_me_outlined),
                label: _PillLabel(text: l10n.openInWaze),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _sharePlace(l10n, place),
          icon: const Icon(Icons.chat_outlined),
          label: Text(l10n.stationShareWhatsappDriver),
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.whatsapp),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _pinToHomeScreen(context, ref, l10n, place),
          icon: const Icon(Icons.add_to_home_screen_outlined),
          label: _PillLabel(text: l10n.addToHomeScreen),
        ),
        const SizedBox(height: 32),
        if (ref.watch(biometricVaultEnabledProvider)) ...<Widget>[
          OutlinedButton.icon(
            onPressed: () => _moveToEncryptedVault(context, ref, l10n, place),
            icon: const Icon(Icons.enhanced_encryption_outlined),
            label: _PillLabel(text: l10n.moveToEncryptedVault),
          ),
          const SizedBox(height: 32),
        ],
        Center(
          child: TextButton.icon(
            onPressed: () => _confirmDelete(context, ref, l10n, place),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            icon: const Icon(Icons.delete_outline),
            label: Text(l10n.delete),
          ),
        ),
      ],
    );
  }

  /// Localized label for a stored contact role tag.
  String _contactRoleLabel(AppLocalizations l10n, String role) {
    switch (role) {
      case 'supervisor':
        return l10n.roleSupervisor;
      case 'support':
        return l10n.roleSupport;
      case 'staff':
        return l10n.roleStaff;
      case 'manager':
      default:
        return l10n.roleManager;
    }
  }

  /// Displays the station's internal contacts (manager/supervisor/support).
  /// No device contacts permission required.
  Widget _buildModernContactsSection(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) {
    final theme = Theme.of(context);
    final List<StationManager> managers = place.managers.isNotEmpty
        ? place.managers
        : (place.displayName != null && place.displayName!.isNotEmpty
              ? <StationManager>[
                  StationManager(
                    name: place.displayName!,
                    phone: place.phoneNumber ?? '',
                  ),
                ]
              : <StationManager>[]);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.contacts_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.stationContactsSectionTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  icon: const Icon(Icons.add, size: 20),
                  onPressed: () => _showContactDialog(context, place),
                ),
              ],
            ),
            const Divider(),
            if (managers.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: TextButton.icon(
                    onPressed: () {
                      _showContactDialog(context, place).then((bool? updated) {
                        if (updated == true && context.mounted) {
                          ref.invalidate(placesProvider);
                        }
                      });
                    },
                    icon: const Icon(Icons.add),
                    label: Text(l10n.stationContactAdd),
                  ),
                ),
              )
            else
              ...managers.asMap().entries.map((entry) {
                final int index = entry.key;
                final StationManager m = entry.value;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.person,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(
                    m.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    <String?>[
                          m.role == null
                              ? null
                              : _contactRoleLabel(l10n, m.role!),
                          m.phone,
                        ]
                        .where((String? s) => s != null && s.isNotEmpty)
                        .join(' · '),
                    style: const TextStyle(fontSize: 13),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.phone_outlined),
                        onPressed: () {
                          _makePhoneCall(m.phone);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () {
                          _removeManager(context, ref, place, index);
                        },
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  /// Opens the modern contact dialog for the given place.
  Future<bool?> _showContactDialog(BuildContext context, Place place) {
    return showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) =>
          ModernContactDialog(place: place),
    );
  }

  /// Starts a phone call for the given manager phone number.
  Future<void> _makePhoneCall(String? phone) async {
    final String cleaned = (phone ?? '').trim();
    if (cleaned.isEmpty) {
      return;
    }
    final Uri uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  /// Removes a manager from the station contact list.
  /// - Admins remove locally + to Firestore immediately.
  /// - Non-admins (including Work edition) remove locally first, then
  ///   surface a pending proposal to Firestore for later sync.
  Future<void> _removeManager(
    BuildContext context,
    WidgetRef ref,
    Place place,
    int index,
  ) async {
    if (place.managers.length <= index) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(context);
    final StationManager removedManager = place.managers[index];
    final List<StationManager> remaining = List<StationManager>.from(
      place.managers,
    )..removeAt(index);

    final Place updatedPlace = remaining.isNotEmpty
        ? place.copyWith(
            displayName: remaining.first.name,
            phoneNumber: remaining.first.phone,
            managers: remaining,
          )
        : place.copyWith(displayName: '', phoneNumber: '', managers: remaining);

    final ProviderContainer container = ProviderScope.containerOf(context);
    final bool isAdmin = container.read(adminSession);

    // Always save locally first (source of truth, survives restarts).
    final placeRepository = ref.read(placeRepositoryProvider);
    final hiveDb = ref.read(hiveDatabaseProvider);
    await placeRepository.saveLocalEdit(updatedPlace);
    final Place? saved = await placeRepository.getById(place.id);
    final Map<String, dynamic> placeData = (saved ?? updatedPlace).toMap();
    await hiveDb.stationBox.put(place.id, placeData);

    if (isAdmin) {
      // Admin: also write to Firestore immediately and refresh.
      await FirebaseFirestore.instance
          .collection('master_stations')
          .doc(place.id)
          .set(<String, dynamic>{
            'stationId': place.id,
            'managerName': updatedPlace.displayName,
            'managerPhone': updatedPlace.phoneNumber,
            'status': 'approved',
            'timestamp': FieldValue.serverTimestamp(),
          });
      ref.invalidate(placesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.stationContactDeleted)));
      }
    } else {
      // Non-admin (including Work edition): surface a pending proposal to
      // Firestore so the change is eventually consistent when the device is
      // back online. Local Hive copy is already authoritative.
      await FirebaseFirestore.instance.collection('pending_updates').add({
        'stationId': place.id,
        'stationName': place.name,
        'type': 'manager_removal',
        'managerName': removedManager.name,
        'managerPhone': removedManager.phone ?? '',
        'managerRole': 'manager',
        'proposedData': {
          'managerName': removedManager.name,
          'managerPhone': removedManager.phone ?? '',
          'managerRole': 'manager',
        },
        'status': 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.stationContactProposalSent)),
        );
      }
    }
  }

  /// Moves the place into the AES-256 encrypted vault.
  Future<void> _moveToEncryptedVault(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);

    final VaultUnlockResult result = await ref
        .read(vaultPlacesProvider.notifier)
        .unlock(reason: l10n.unlockToMoveToEncryptedVault);
    if (!context.mounted) return;

    switch (result) {
      case VaultUnlockResult.denied:
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.authenticationFailed)),
        );
        return;
      case VaultUnlockResult.pinRejected:
      case VaultUnlockResult.pinLockedOut:
        // The biometric path never produces these.
        return;
      case VaultUnlockResult.unlocked:
      case VaultUnlockResult.unlockedUnverified:
        break;
    }
    if (result == VaultUnlockResult.unlockedUnverified) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.noDeviceSecurityWarning)),
      );
    }

    await ref.read(vaultPlacesProvider.notifier).moveIn(place);
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(content: Text(l10n.moveToEncryptedVaultDone)),
    );
    // The place is no longer in the plain list, so leave its detail screen.
    navigator.pop();
  }

  Future<void> _pickEmoji(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(l10n.emojiPickTitle, style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: PlaceEmojiResolver.pickerEmojis
                      .map((String e) => InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.of(sheetContext).pop(e),
                            child: Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(e, style: const TextStyle(fontSize: 24)),
                            ),
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (picked == null || !context.mounted) return;
    Haptics.light();
    await ref.read(placesProvider.notifier).save(place.copyWith(emoji: picked));
  }

  /// Copies the place coordinates and plus code to the clipboard.
  Future<void> _copyCoordinates(
    BuildContext context,
    AppLocalizations l10n,
    Place place,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    Haptics.light();
    // Include the Plus Code so the pasted text works everywhere, even in apps
    // that only understand Open Location Codes.
    final String text =
        '${place.formattedCoordinates}\\n${l10n.plusCode}: ${place.plusCode}';
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(l10n.coordinatesCopied)));
  }

  /// Navigates to the place coordinates.
  Future<void> _navigate(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (place.isLocked) {
      final bool allowed = await ensureUnlocked(
        ref,
        l10n: l10n,
        reason: l10n.unlockToNavigate,
        messenger: messenger,
        allowWhenUnavailable: true,
      );
      if (!allowed) return;
    }
    Haptics.light();
    final bool launched = await ref
        .read(navigationServiceProvider)
        .navigate(place.latitude, place.longitude);
    if (!launched) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.locationUnavailable)));
    }
  }

  /// Opens the place in Google Maps.
  Future<void> _openInGoogleMaps(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    if (place.isLocked) {
      final bool allowed = await ensureUnlocked(
        ref,
        l10n: l10n,
        reason: l10n.unlockToNavigate,
        messenger: ScaffoldMessenger.of(context),
        allowWhenUnavailable: true,
      );
      if (!allowed) return;
    }
    Haptics.light();
    await ref
        .read(navigationServiceProvider)
        .openInGoogleMaps(place.latitude, place.longitude);
  }

  /// Opens the place in Waze.
  Future<void> _openInWaze(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    if (place.isLocked) {
      final bool allowed = await ensureUnlocked(
        ref,
        l10n: l10n,
        reason: l10n.unlockToNavigate,
        messenger: ScaffoldMessenger.of(context),
        allowWhenUnavailable: true,
      );
      if (!allowed) return;
    }
    Haptics.light();
    await ref
        .read(navigationServiceProvider)
        .navigateWithWaze(place.latitude, place.longitude);
  }

  /// Shares station name, ID, and Google Maps location link via the system
  /// share sheet so the user can pick WhatsApp, WhatsApp Business, or any app.
  /// Does NOT include manager names, phone numbers, or other personal details.
  Future<void> _sharePlace(AppLocalizations l10n, Place place) async {
    final String googleMapsLink =
        'https://www.google.com/maps/search/?api=1&query=${place.latitude},${place.longitude}';

    final String message = l10n.stationShareFormattedText(
      place.name,
      place.id,
      googleMapsLink,
    );

    await SharePlus.instance.share(ShareParams(text: message));
  }

  /// Confirms place deletion.
  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    Haptics.light();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.deletePlaceTitle),
        content: Text(l10n.deletePlaceMessage(place.name)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    await ref.read(placesProvider.notifier).delete(place.id);
    messenger.showSnackBar(SnackBar(content: Text(l10n.placeDeleted)));
    if (context.mounted) navigator.pop();
  }

  /// Asks Android to pin a launcher shortcut for this place.
  ///
  /// Locked places are refused by the service itself: the launcher label would
  /// disclose masked content before any unlock prompt.
  Future<void> _pinToHomeScreen(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    Haptics.light();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    if (defaultTargetPlatform != TargetPlatform.android) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.shortcutUnsupported)));
      return;
    }

    final bool pinned = await ref
        .read(homeShortcutServiceProvider)
        .pinToHomeScreen(place);
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(pinned ? l10n.shortcutRequested : l10n.shortcutUnavailable),
      ),
    );
  }

  /// Submits a station update proposal to the admin channel.
  Future<void> _submitStationUpdate(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    Haptics.light();

    // 1️⃣ Check that this is a default station (isCustom == false) and isDefault == true.
    // Custom user places should never show this button (kept 100% private).
    if (place.isCustom == true) {
      // Should not reach here, but guard anyway.
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.stationCustomPlacePrivate)));
      return;
    }

    if (place.isDefault != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.stationOnlyDefaultSubmittable)),
      );
      return;
    }

    // 2️⃣ Open the AddPlaceScreen pre-filled with the current place data,
    //     allowing the user to make/propose changes.
    //     In a full implementation, this would capture before/after state and
    //     call StationUpdateService.submitStationUpdate().
    //     For this demo, we navigate to the edit screen.
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AddPlaceScreen(place: place)),
    );
  }
}

/// A simple data model for a device contact, used by the contact picker.
class ContactModel {
  /// The contact's unique identifier (raw contact ID).
  final String id;

  /// The contact's display name.
  final String name;

  /// The contact's primary phone number.
  final String phone;

  ContactModel({required this.id, required this.name, required this.phone});
}

/// A widget that displays when no place is found.
class _MissingPlace extends StatelessWidget {
  const _MissingPlace({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => Center(child: Text(l10n.errorGeneric));
}

/// The editable hybrid category badge plus the 1-Tap Vibe selector.
///
/// Both controls persist immediately through [PlacesNotifier] so the change is
/// never lost by navigating away without saving.
class _CategoryAndVibeCard extends ConsumerWidget {
  const _CategoryAndVibeCard({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool locked = place.isCategoryLocked;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.category_outlined,
                  size: 20,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.selectCategory,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                CategoryIconBadge(
                  category: place.category,
                  isLocked: locked,
                  onTap: () => _pickCategory(context, ref),
                ),
                const SizedBox(width: 8),
                if (!locked)
                  Expanded(
                    child: Text(
                      l10n.categoryAutoDetected,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            VibeChipSelector(
              vibe: place.vibe,
              onChanged: (PlaceVibe? vibe) =>
                  ref.read(placesProvider.notifier).setVibe(place.id, vibe),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCategory(BuildContext context, WidgetRef ref) async {
    // The "Auto" row shows what the classifier would pick right now, using the
    // same [Place.behaviorInput] the persistence layer uses.
    final PlaceCategory autoDetected = const ScientificInsightEngine()
        .classifyPlace(place.copyWith(isCategoryLocked: false).behaviorInput)
        .category;

    final CategoryPickerResult? result = await showCategoryPickerSheet(
      context: context,
      currentCategory: place.category,
      autoCategory: autoDetected,
      isCategoryLocked: place.isCategoryLocked,
    );
    if (result == null) return;
    Haptics.light();
    await ref
        .read(placesProvider.notifier)
        .setCategory(
          place.id,
          result.category,
          locked: result.isLocked,
        );
  }
}

/// A compact, localized current-weather / nowcast / active-alert badge shown
/// on the Place Detail screen for the saved place's coordinates.
class _WeatherSummaryCard extends ConsumerWidget {
  const _WeatherSummaryCard({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final String language = Localizations.localeOf(context).languageCode;

    final AsyncValue<WeatherPayload?> weatherAsync = ref.watch(
      weatherPayloadProvider(
        (lat: place.latitude, lon: place.longitude, language: language),
      ),
    );

    String? currentPhrase;
    double? currentTemp;
    String? imminentRainPhrase;
    bool hasActiveAlert = false;
    String? activeAlertCategory;

    final WeatherPayload? weatherPayload = weatherAsync.asData?.value;
    if (weatherPayload != null) {
      final current = weatherPayload.currentConditions;
      if (current != null) {
        currentPhrase = current.phrase;
        currentTemp = current.temperature;
      }

      final minute = weatherPayload.minuteForecast;
      if (minute != null) {
        final imminent = minute.intervals.firstWhere(
          (i) => i.dbz > 0,
          orElse: () => MinuteInterval(
            startTime: DateTime.now(),
            minute: 0,
            dbz: 0,
            shortPhrase: '',
          ),
        );
        if (imminent.dbz > 0) {
          imminentRainPhrase = imminent.shortPhrase;
        }
      }

      final alerts = weatherPayload.severeAlerts;
      if (alerts.isNotEmpty) {
        hasActiveAlert = true;
        activeAlertCategory = alerts.first.category;
      }
    }

    final Color textPrimary = colorScheme.onSurface;
    final Color textMuted = colorScheme.onSurfaceVariant;
    final bool isLoading = weatherAsync.isLoading;
    final bool hasCondition = currentPhrase != null || currentTemp != null;

    return Card(
      margin: EdgeInsets.zero,
      color: colorScheme.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.cloud_outlined,
                  size: 16,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  l10n.weather_title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isLoading && !hasCondition) ...<Widget>[
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.weather_loading,
                      style: theme.textTheme.bodySmall?.copyWith(color: textMuted),
                    ),
                  ),
                ],
              ),
            ] else if (hasCondition) ...<Widget>[
              Text(
                _conversationalWeatherLine(
                  l10n: l10n,
                  tempC: currentTemp,
                  phrase: currentPhrase ?? '',
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: textPrimary,
                  height: 1.4,
                ),
              ),
            ] else ...<Widget>[
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => ref.invalidate(weatherPayloadProvider((
                  lat: place.latitude,
                  lon: place.longitude,
                  language: language,
                ))),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.cloud_off_outlined, size: 16, color: textMuted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n.weather_unavailable,
                          style: theme.textTheme.bodySmall?.copyWith(color: textMuted),
                        ),
                      ),
                      Icon(Icons.refresh, size: 16, color: textMuted),
                    ],
                  ),
                ),
              ),
            ],
            if (imminentRainPhrase != null) ...<Widget>[
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  const Text('🌧️', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.weatherCareRainSoon(imminentRainPhrase),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (hasActiveAlert) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.error.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.warning_amber_outlined,
                      size: 14,
                      color: colorScheme.error,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        l10n.weather_active_alert(activeAlertCategory ?? ''),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _conversationalWeatherLine({
    required AppLocalizations l10n,
    required double? tempC,
    required String phrase,
  }) {
    final String lower = phrase.toLowerCase();
    final String t = tempC != null ? '${tempC.toStringAsFixed(0)}°' : '';
    final bool fog = lower.contains('fog') || lower.contains('mist') || lower.contains('haze') || lower.contains('dust') || lower.contains('شبورة') || lower.contains('ضباب');
    final bool rain = lower.contains('rain') || lower.contains('drizzle') || lower.contains('shower') || lower.contains('مطر');
    final bool hot = (tempC != null && tempC >= 35) || lower.contains('hot');
    final bool nice = tempC != null && tempC >= 18 && tempC <= 30 && !rain && !fog;

    if (fog) return l10n.weatherCareFogInline(t);
    if (rain) return l10n.weatherCareRainInline(t);
    if (hot) return l10n.weatherCareHeatInline(t);
    if (nice) return l10n.weatherCareNiceInline(t);
    // Fallback: still conversational with emoji.
    final String lead = rain ? '🌧️' : fog ? '🌫️' : (tempC != null && tempC >= 30 ? '☀️' : '🌤️');
    final String tempPart = t.isNotEmpty ? '$t ' : '';
    return '$lead $tempPart${phrase.isEmpty ? l10n.weather_unknown : phrase}';
  }

}

/// A pill-button label that shrinks to fit rather than clipping or overflowing
/// when the system accessibility font size is turned all the way up.
class _PillLabel extends StatelessWidget {
  const _PillLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: Text(text, maxLines: 1),
    );
  }
}
class _QuickEmojiNotesCard extends ConsumerWidget {
  const _QuickEmojiNotesCard({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final List<({String emoji, String label, String note})> actions =
        <({String emoji, String label, String note})>[
      (emoji: '⛽', label: l10n.quickNoteRefueled, note: l10n.quickNoteRefueled),
      (emoji: '☕', label: l10n.quickNoteCoffee, note: l10n.quickNoteCoffee),
      (emoji: '🤝', label: l10n.quickNoteMetContact, note: l10n.quickNoteMetContact),
      (emoji: '🚦', label: l10n.quickNoteHeavyTraffic, note: l10n.quickNoteHeavyTraffic),
      (emoji: '🅿️', label: l10n.quickNoteParkedHere, note: l10n.quickNoteParkedHere),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.bolt_outlined, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.quickNotesTitle,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: actions.map((a) {
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ActionChip(
                      label: Text(a.label),
                      onPressed: () => _append(context, ref, l10n, a.emoji, a.note),
                      side: BorderSide(color: theme.colorScheme.outlineVariant),
                      backgroundColor: theme.colorScheme.surface,
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _append(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    String emoji,
    String note,
  ) async {
    Haptics.light();
    final DateTime now = DateTime.now();
    final String line = QuickNoteFormatter.formatLine(emoji: emoji, note: note, now: now);
    final String updatedNotes = QuickNoteFormatter.append(
      existingNotes: place.notes,
      emoji: emoji,
      note: note,
      now: now,
    );
    await ref.read(placesProvider.notifier).save(place.copyWith(notes: updatedNotes));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.quickNoteAdded(line))),
    );
  }
}
