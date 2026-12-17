import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import 'package:routenote/src/core/utils/date_formats.dart';
import 'package:routenote/src/core/utils/haptics.dart';
import 'package:routenote/src/core/utils/place_emoji_resolver.dart';
import 'package:routenote/src/core/utils/quick_note_formatter.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/domain/science/behavioral_models.dart';
import 'package:routenote/domain/science/scientific_insight_engine.dart';
import 'package:routenote/l10n/generated/app_localizations.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/lock_gate.dart';
import 'package:routenote/src/features/add_place/add_place_screen.dart';
import 'package:routenote/src/features/places/widgets/category_icon_badge.dart';
import 'package:routenote/src/features/places/widgets/category_picker_sheet.dart';
import 'package:routenote/src/features/places/widgets/vibe_chip_selector.dart';
import 'package:routenote/src/features/saved_places/domain/usecases/unlock_vault.dart';
import 'package:routenote/src/features/saved_places/presentation/providers/saved_places_providers.dart';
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
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AddPlaceScreen(place: place))),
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
          icon: const Icon(Icons.share_outlined),
          label: Text(l10n.shareViaSystem),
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

  /// Shares the place name and Google Maps location link via the system share sheet.
  Future<void> _sharePlace(AppLocalizations l10n, Place place) async {
    final String googleMapsLink =
        'https://www.google.com/maps/search/?api=1&query=${place.latitude},${place.longitude}';
    final String message = '${place.name}\n$googleMapsLink';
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
