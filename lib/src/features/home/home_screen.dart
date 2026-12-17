import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/models/agent_insight.dart';
import '../../data/models/place.dart';
import '../../data/remote/auth_service.dart';
import '../../core/utils/place_emoji_resolver.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/arabic_normalizer.dart';
import '../../core/utils/haversine.dart';
import '../../core/utils/haptics.dart';
import '../../providers/app_providers.dart';
import '../../services/analytics_service.dart';
import '../../services/app_logger.dart';
import '../../services/location_parser.dart';
import '../../services/lock_gate.dart';
import '../../services/navigation_service.dart';
import '../../widgets/qibla_indicator.dart';
import '../add_place/add_place_screen.dart';
import '../admin/admin_approval_card.dart';
import '../admin/admin_approval_screen.dart';
import '../place_detail/place_detail_screen.dart';
import '../../widgets/beta_badge.dart';
import '../settings/settings_screen.dart';
import 'widgets/auto_motion_card.dart';
import 'widgets/location_status_chip.dart';
import 'widgets/place_actions_sheet.dart';
import 'widgets/place_card.dart';
import 'widgets/qr_code_dialog.dart';
import 'widgets/smart_insights_card.dart';
import 'widgets/smart_insights_widget.dart';

/// Applies the Home search query without turning masked locked places into an
/// oracle over their real name, notes or derived Plus Code.
///
/// Locked places stay in the unfiltered list (still masked) and are only
/// revealed through the explicit vault unlock flow.
List<Place> filterPlacesForQuery(List<Place> places, String query) {
  final String normalized = query.trim().toLowerCase();
  if (normalized.isEmpty) return places;
  return places
      .where(
        (Place p) =>
            !p.isLocked &&
            (p.name.toLowerCase().contains(normalized) ||
                p.notes.toLowerCase().contains(normalized) ||
                p.plusCode.toLowerCase().contains(normalized)),
      )
      .toList();
}

/// The main screen: search, list, add-location menu, sync + settings actions.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const LocationParser _parser = LocationParser();

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _emojiFilter;

  /// Guards the one-time "sync on open" check for a cached session.
  bool _checkedInitialSession = false;

  /// Dynamic Island expansion state toggles.
  bool _isCompassExpanded = false;

  @override
  void initState() {
    super.initState();
    // Measure time-to-first-frame for the primary screen.
    final Stopwatch stopwatch = Stopwatch()..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(appHealthLoggerProvider).logUiLatency('home', stopwatch.elapsed);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openAddPlace({double? latitude, double? longitude, String? name, LocationEntryMode? mode}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AddPlaceScreen(
          initialLatitude: latitude,
          initialLongitude: longitude,
          initialName: name,
          initialMode: mode,
        ),
      ),
    );
  }

  /// Opens the "Add location" bottom sheet with the three capture options.
  Future<void> _showAddLocationOptions() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    Haptics.light();
    await showModalBottomSheet<void>(
      context: context,
      // Defaults to half-screen; allow full height so the options never
      // overflow on small screens / large text scales.
      isScrollControlled: true,
      showDragHandle: true,
      // Design-system motion: a 250ms ease-out slide-up, or instant when the
      // OS "Reduce Motion" setting is on.
      sheetAnimationStyle: AppMotion.sheetAnimationStyle(context),
      builder: (BuildContext sheetContext) => SheetEntrance(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                  child: Text(
                    l10n.addLocation,
                    style: Theme.of(sheetContext).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.my_location),
                  title: Text(l10n.addCurrentLocation),
                  subtitle: Text(l10n.addCurrentLocationSubtitle),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openAddPlace(mode: LocationEntryMode.gps);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.auto_awesome),
                  title: Text(l10n.aiSmartPaste),
                  subtitle: Text(l10n.aiSmartPasteSubtitle),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _handleSmartPaste();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.edit_location_alt_outlined),
                  title: Text(l10n.enterCoordinates),
                  subtitle: Text(l10n.enterCoordinatesSubtitle),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openAddPlace(mode: LocationEntryMode.manual);
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Reads the clipboard, parses a map link / raw coordinates and pre-fills the
  /// Add Location form.
  Future<void> _handleSmartPaste() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    String text = '';
    try {
      final ClipboardData? data = await Clipboard.getData(Clipboard.kTextPlain);
      text = data?.text?.trim() ?? '';
    } catch (_) {
      text = '';
    }

    ParsedLocation? parsed;
    if (text.isNotEmpty) {
      parsed = _parser.parse(text);
      if (parsed == null && _parser.looksLikeShortMapLink(text)) {
        parsed = await _parser.resolveShortLink(text);
      }
    }

    if (!mounted) return;
    if (parsed == null) {
      AppLogger.log(
        category: 'LOCATION_PARSER',
        message: 'Failed to parse clipboard location',
        error: '"$text" did not match the maps/regex patterns',
        level: LogLevel.warning,
      );
      ref
          .read(appHealthLoggerProvider)
          .logParseFailure(
            source: 'clipboard',
            shortLink: text.isNotEmpty && _parser.looksLikeShortMapLink(text),
          );
      messenger.showSnackBar(SnackBar(content: Text(l10n.clipboardNoLocation)));
      return;
    }

    _openAddPlace(
      latitude: parsed.latitude,
      longitude: parsed.longitude,
      name: parsed.name ?? _parser.guessName(text),
    );
  }

  void _openPlace(BuildContext context, Place place) async {
    if (place.isLocked) {
      final bool allowed = await ensureUnlocked(
        ref,
        l10n: AppLocalizations.of(context),
        reason: AppLocalizations.of(context).unlockToContinue,
        messenger: ScaffoldMessenger.of(context),
        allowWhenUnavailable: true,
      );
      if (!allowed || !context.mounted) return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaceDetailScreen(placeId: place.id),
      ),
    );
  }

  Future<void> _navigateToPlace(Place place) async {
    if (place.isLocked) {
      final bool allowed = await ensureUnlocked(
        ref,
        l10n: AppLocalizations.of(context),
        reason: AppLocalizations.of(context).unlockToNavigate,
        messenger: ScaffoldMessenger.of(context),
        allowWhenUnavailable: true,
      );
      if (!allowed) return;
    }
    Haptics.light();
    final NavigationService nav = ref.read(navigationServiceProvider);
    final bool launched = await nav.navigate(place.latitude, place.longitude);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).locationUnavailable),
        ),
      );
    }
  }

  /// Opens a Quick Actions bottom sheet on long-press.
  ///
  /// Provides quick access to system sharing, copy formatted text,
  /// copy map link, and navigate in Google Maps.
  Future<void> _showPlaceActions(Place place) async {
    Haptics.light();

    // A locked place is masked everywhere else (title, notes, coordinates), so
    // its long-press menu must be the gated action strip — the station
    // quick-share sheet below prints the raw name and coordinates, which would
    // reveal content without an identity check. Unlocked places keep the
    // station sharing shortcuts.
    if (place.isLocked) {
      final PlaceActionResult? result = await showPlaceActionsSheet(
        context,
        place,
      );
      if (result != PlaceActionResult.shareQr || !mounted) return;

      final bool allowed = await ensureUnlocked(
        ref,
        l10n: AppLocalizations.of(context),
        reason: AppLocalizations.of(context).unlockToShareQr,
        messenger: ScaffoldMessenger.of(context),
        allowWhenUnavailable: true,
      );
      if (!allowed || !mounted) return;
      await showPlaceQrDialog(context, place);
      return;
    }

    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);

    final String googleMapsLink =
        'https://www.google.com/maps/search/?api=1&query=${place.latitude},${place.longitude}';
    final String formattedText = l10n.stationShareFormattedText(
      place.name,
      place.id,
      googleMapsLink,
    );

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Header
                Text(
                  place.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  place.id,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                // Option 1: Share via the system share sheet
                ListTile(
                  leading: const Icon(
                    Icons.chat_outlined,
                    color: AppColors.whatsapp,
                  ),
                  title: Text(l10n.stationShareWhatsappDriver),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _sharePlaceSheet(formattedText);
                  },
                ),
                // Option 2: Copy formatted text
                ListTile(
                  leading: const Icon(Icons.copy_all_outlined),
                  title: Text(l10n.stationCopyFormattedText),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Clipboard.setData(ClipboardData(text: formattedText));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.stationFormattedTextCopied)),
                    );
                  },
                ),
                // Option 3: Copy map link only
                ListTile(
                  leading: const Icon(Icons.link_outlined),
                  title: Text(l10n.stationCopyGoogleMapsLink),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    Clipboard.setData(ClipboardData(text: googleMapsLink));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.stationGoogleMapsLinkCopied)),
                    );
                  },
                ),
                // Option 4: Navigate in Google Maps
                ListTile(
                  leading: const Icon(Icons.navigation_outlined),
                  title: Text(l10n.openInGoogleMaps),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openInGoogleMaps(context, ref, l10n, place);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _sharePlaceSheet(String message) async {
    // Use the system share sheet so the user can pick WhatsApp, WhatsApp
    // Business, or any other installed app instead of forcing one target.
    await SharePlus.instance.share(ShareParams(text: message));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);

    // When a Google session is restored or a new one is signed in, back up the
    // local database automatically ("sync on open").
    ref.listen<AsyncValue<AuthUser?>>(authProvider, (prev, next) {
      if (next.isLoading) return;
      final AuthUser? user = next.value;
      if (user != null && prev?.value == null) {
        _scheduleSyncOnOpen();
      }
    });

    // A cached session is already signed in on the very first frame, so the
    // listener above never sees the null -> user transition. Kick off the
    // "sync on open" once for that case.
    if (!_checkedInitialSession) {
      _checkedInitialSession = true;
      if (ref.read(authProvider).value != null) {
        _scheduleSyncOnOpen();
      }
    }

    final AsyncValue<List<Place>> placesAsync = ref.watch(placesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(child: Text(l10n.placesTitle)),
            const SizedBox(width: 8),
            const BetaBadge(),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.addLocation,
            onPressed: _showAddLocationOptions,
            icon: const Icon(Icons.add),
          ),
          // Single tap opens the full compass sheet; long press toggles the
          // Dynamic Island slot above the search bar.
          GestureDetector(
            onLongPress: () {
              // Only the expand counts as "opening" the compass, so collapsing
              // the island never logs an event.
              final bool opening = !_isCompassExpanded;
              setState(() {
                _isCompassExpanded = opening;
              });
              if (opening) _trackCompassOpened();
            },
            // The tooltip uses a manual trigger so it never competes for the
            // long press (a default long-press tooltip would swallow it and the
            // island would never expand). Hover on desktop/web still shows it, and
            // the icon keeps the accessible label either way.
            child: Tooltip(
              message: l10n.compassTitle,
              triggerMode: TooltipTriggerMode.manual,
              child: IconButton(
                onPressed: _openOfflineCompass,
                icon: SvgPicture.asset(
                  'assets/icons/compass.svg',
                  // The glyph is the same asset in both states; the key and the
                  // tint carry the collapsed/open distinction the old
                  // explore_outlined/explore pair expressed.
                  key: ValueKey<String>(
                    _isCompassExpanded
                        ? 'compass-action-expanded'
                        : 'compass-action-collapsed',
                  ),
                  width: 22,
                  height: 22,
                  colorFilter: ColorFilter.mode(
                    _isCompassExpanded
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                    BlendMode.srcIn,
                  ),
                  semanticsLabel: l10n.compassTitle,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: l10n.settingsTitle,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: _buildBody(placesAsync, l10n),
    );
  }

  Widget _buildEmojiFilterBar(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    const List<String> filters = <String>['⛽', '🏠', '☕', '🛠️', '🏢', '😍', '😐', '😤'];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
        itemCount: filters.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int index) {
          final bool isAll = index == 0;
          final String? value = isAll ? null : filters[index - 1];
          final bool selected = _emojiFilter == value;
          final String label = isAll ? '✨' : value!;
          return ChoiceChip(
            showCheckmark: false,
            selected: selected,
            onSelected: (_) {
              Haptics.light();
              setState(() => _emojiFilter = selected ? null : value);
            },
            label: Text(label, style: const TextStyle(fontSize: 18)),
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            visualDensity: VisualDensity.compact,
            backgroundColor: colors.surface,
            selectedColor: colors.primary.withValues(alpha: 0.12),
            side: BorderSide(
              color: selected
                  ? colors.primary.withValues(alpha: 0.45)
                  : colors.outlineVariant,
            ),
          );
        },
      ),
    );
  }

  bool _matchesEmojiFilter(Place place) {
    return PlaceEmojiResolver.matchesEmojiFilter(place, _emojiFilter);
  }

  /// The block above the saved-places list: compass slot, search, location
  /// status and the AutoMotion / Smart Insights cards.
  ///
  /// It scrolls **with** the list instead of sitting in a fixed header above
  /// it. AutoMotion is on by default, so this stack is tall enough to overflow
  /// a short viewport (an 800×600 window lost 24 px); a fixed header would then
  /// either clip the cards or starve the list of its remaining height.
  Widget _buildHeader(AppLocalizations l10n) {
    final bool smartInsightsEnabled = ref.watch(smartInsightsEnabledProvider);
    final bool isWorkEdition = ref.watch(appEditionProvider) == AppEdition.work;
    final bool hasSmartAlerts =
        (ref.watch(agentProvider).value ?? const <AgentInsight>[])
            .any((AgentInsight insight) => insight.isActionableAlert);

    return Column(
      children: <Widget>[
        // Dynamic Island expansion slot: long-pressing the compass action in
        // the app bar toggles the live Qibla indicator above the search bar.
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          child: _isCompassExpanded
              ? Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
                  child: QiblaIndicator(
                    locationHub: ref.read(locationHubProvider),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (String value) {
              setState(() => _query = value.trim().toLowerCase());
            },
            decoration: InputDecoration(
              hintText: l10n.searchHint,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  // Clipboard paste button
                  IconButton(
                    icon: const Icon(Icons.content_paste, size: 20),
                    onPressed: () async {
                      final ClipboardData? data = await Clipboard.getData(
                        Clipboard.kTextPlain,
                      );
                      final String text = data?.text?.trim() ?? '';
                      if (text.isNotEmpty) {
                        _searchController.text = text;
                        setState(() => _query = text.toLowerCase());
                      }
                    },
                    tooltip: l10n.pasteAndSearch,
                  ),
                  if (_query.isNotEmpty)
                    IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.clear, size: 20),
                    ),
                ],
              ),
            ),
          ),
        ),
        _buildEmojiFilterBar(context),
        const LocationStatusChip(),
        // Admin Approval card for managing pending station updates.
        // Shown only for the default admin user or when admin session is unlocked.
        if (_showAdminApprovalCard(ref, l10n)) const AdminApprovalCard(),
        // AutoMotion is a personal-app feature; Work Edition is a no-automation,
        // offline-first build, so the AutoMotion UI must never appear there while
        // staying intact for the personal app. Keep the card on screen while
        // AutoMotion is enabled, or while the day already has recorded motion,
        // so paused users can still see today's totals from the Paused badge.
        if (ref.watch(automotionAvailableProvider) &&
            (ref.watch(autoMotionEnabledProvider) ||
                ref.watch(autoMotionControllerProvider).totalKm > 0))
          const AutoMotionCard(),
        // Smart Insights is hidden completely when there are zero active
        // actionable alerts (Work Edition keeps its fleet-stats widget).
        if (smartInsightsEnabled && isWorkEdition)
          const SmartInsightsWidget()
        else if (smartInsightsEnabled && hasSmartAlerts)
          const SmartInsightsCard(),
      ],
    );
  }

  /// One scroll surface for the header and the saved places.
  ///
  /// Whether to show the Admin Approval card.
  ///
  /// Admin Approval is a Work Edition capability. It stays hidden in
  /// AutoMotion and is shown only for the default admin user or when an
  /// admin session is unlocked.
  bool _showAdminApprovalCard(WidgetRef ref, AppLocalizations l10n) {
    if (ref.watch(appEditionProvider) != AppEdition.work) return false;
    final authUser = ref.read(authProvider).value;
    final isDefaultAdmin = authUser?.email == 'nader.adel7777@gmail.com';
    final isAdminSessionUnlocked = ref.watch(adminSession);
    return isDefaultAdmin || isAdminSessionUnlocked;
  }

  /// One scroll surface for the header and the saved places.
  ///
  /// A fixed header above an `Expanded` list cannot guarantee room for both:
  /// now that AutoMotion's card is always present the block is taller than a
  /// short viewport. Slivers let the cards scroll away instead of overflowing,
  /// and one [RefreshIndicator] still owns pull-to-refresh in every state.
  Widget _buildBody(
    AsyncValue<List<Place>> placesAsync,
    AppLocalizations l10n,
  ) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverToBoxAdapter(child: _buildHeader(l10n)),
          ..._buildPlaceSlivers(placesAsync, l10n),
        ],
      ),
    );
  }

  /// The saved-places half of the scroll view: a status state or the list.
  List<Widget> _buildPlaceSlivers(
    AsyncValue<List<Place>> placesAsync,
    AppLocalizations l10n,
  ) {
    return placesAsync.when(
      loading: () => const <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
      error: (Object error, StackTrace stackTrace) => <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: _MessageContent(
            icon: Icons.error_outline,
            title: l10n.errorGeneric,
            message: '$error',
          ),
        ),
      ],
      data: (List<Place> allPlaces) {
        // Hidden places live only in the Settings → Hidden Vault.
        // Vaulted places are also excluded from the main list unless the vault
        // is explicitly opened via the SavedPlacesVaultScreen.
        final List<Place> places = allPlaces
            .where((Place place) => !place.isHidden && !place.isVaulted)
            .toList();

        if (places.isEmpty && _query.isEmpty) {
          return <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: _MessageContent(
                icon: Icons.place_outlined,
                title: l10n.emptyPlacesTitle,
                message: l10n.emptyPlacesMessage,
              ),
            ),
          ];
        }

        // Try to parse a location from the search query
        ParsedLocation? parsedLocation;
        if (_query.isNotEmpty) {
          parsedLocation = _parser.parse(_query);
          if (parsedLocation == null && _parser.looksLikeShortMapLink(_query)) {
            // For short links, we can't resolve synchronously, skip
          }
        }

        // Locked places stay in the unfiltered list (still masked) and are only
        // revealed through the explicit vault unlock flow.
        final List<Place> filtered = places.where((Place p) {
          if (_emojiFilter != null && !_matchesEmojiFilter(p)) return false;
          if (_query.isEmpty) return true;
          if (p.isLocked) return false;
          // Tokenized search: split query into individual words
          final String normalizedQuery = ArabicNormalizer.normalize(_query);
          final List<String> queryTokens = normalizedQuery
              .split(RegExp(r'\s+'))
              .where((String t) => t.isNotEmpty)
              .toList();

          // If no tokens, match nothing
          if (queryTokens.isEmpty) return false;

          // Normalize station fields
          final String normalizedName = ArabicNormalizer.normalize(p.name);
          final String normalizedNotes = ArabicNormalizer.normalize(p.notes);
          final String normalizedPlusCode = ArabicNormalizer.normalize(p.plusCode);
          final String normalizedId = p.id.toLowerCase();

          // A station matches if ALL query tokens exist anywhere in the fields
          return queryTokens.every(
            (String token) =>
                normalizedName.contains(token) ||
                normalizedNotes.contains(token) ||
                normalizedPlusCode.contains(token) ||
                normalizedId.contains(token),
          );
        }).toList();

        // If a location was parsed, sort by distance
        if (parsedLocation != null && filtered.isNotEmpty) {
          final ParsedLocation parsed = parsedLocation;
          filtered.sort((Place a, Place b) {
            final double distA = Haversine.distanceKm(
              parsed.latitude,
              parsed.longitude,
              a.latitude,
              a.longitude,
            );
            final double distB = Haversine.distanceKm(
              parsed.latitude,
              parsed.longitude,
              b.latitude,
              b.longitude,
            );
            return distA.compareTo(distB);
          });
        } else {
          // Pinned places first, then newest → oldest.
          filtered.sort((Place a, Place b) {
            if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
            return b.timestamp.compareTo(a.timestamp);
          });
        }

        if (filtered.isEmpty) {
          return <Widget>[
            SliverFillRemaining(
              hasScrollBody: false,
              child: _MessageContent(
                icon: Icons.search_off,
                title: l10n.noSearchResults,
              ),
            ),
          ];
        }

        return <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            sliver: SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(height: 10),
              itemBuilder: (BuildContext context, int index) {
                final Place place = filtered[index];
                // Staggered fade + rise so the list settles in instead of
                // snapping into place.
                return StaggeredReveal(
                  index: index,
                  child: PlaceCard(
                    place: place,
                    onTap: () => _openPlace(context, place),
                    onNavigate: () => _navigateToPlace(place),
                    onLongPress: () => _showPlaceActions(place),
                  ),
                );
              },
            ),
          ),
        ];
      },
    );
  }

  /// Backs up local data once a session is available, deferred out of build so
  /// no provider state is modified while the widget tree is building.
  ///
  /// Automatic, not user-initiated: this runs on every launch, so it must not
  /// re-establish the Google session — the platform call behind that is
  /// allowed to raise the Credential Manager chooser, which would steal the
  /// focus right back off the Home screen the user just opened.
  void _scheduleSyncOnOpen() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(syncControllerProvider.notifier).syncNow();
    });
  }

  /// Pull-to-refresh performs a sync, then the places list is reloaded.
  ///
  /// User-initiated: the user asked for fresh data, so re-establishing the
  /// session here is expected.
  ///
  /// The Smart Insights card is derived from the **health log**, not from the
  /// places list, so `syncNow`'s `placesProvider` reload alone is not enough:
  /// when the download changes nothing the list still re-emits, but a stale
  /// "A sync didn't finish" banner would only be re-evaluated if the agent runs
  /// again. Re-running it here makes the recovery visible on the same pull that
  /// fixed it.
  Future<void> _refresh() async {
    await ref
        .read(syncControllerProvider.notifier)
        .syncNow(userInitiated: true);
    if (!mounted) return;
    unawaited(ref.read(agentProvider.notifier).refresh());
  }

  /// Opens the place in Google Maps.
  Future<void> _openInGoogleMaps(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Place place,
  ) async {
    Haptics.light();
    final NavigationService nav = ref.read(navigationServiceProvider);
    await nav.openInGoogleMaps(place.latitude, place.longitude);
  }

  /// Records that the Qibla compass became visible to the user. Fired by both
  /// entry points (the Dynamic Island expansion and the full sheet).
  void _trackCompassOpened() {
    unawaited(
      ref
          .read(analyticsServiceProvider)
          .logEvent(AnalyticsEvents.qiblaCompassOpened),
    );
  }

  /// Opens the offline compass: a full sheet with the live Qibla indicator,
  /// which fuses the magnetometer heading with the GPS position.
  Future<void> _openOfflineCompass() async {
    Haptics.light();
    _trackCompassOpened();
    // The Dynamic Island slot above the search bar renders its own
    // QiblaIndicator. Mounting this sheet on top would leave both alive at once
    // — two magnetometer streams and two GPS subscriptions — so collapse the
    // slot for the sheet's lifetime and restore it afterwards. That keeps
    // exactly one live sensor subscription at any time.
    final bool wasExpanded = _isCompassExpanded;
    if (wasExpanded) {
      setState(() => _isCompassExpanded = false);
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                AppLocalizations.of(sheetContext).compassTitle,
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              QiblaIndicator(locationHub: ref.read(locationHubProvider)),
            ],
          ),
        ),
      ),
    );
    if (!mounted || !wasExpanded) return;
    setState(() => _isCompassExpanded = true);
  }
}

/// Centered icon + text state used by the list's empty, no-results and error
/// slivers.
///
/// It paints only the content: the surrounding [CustomScrollView] already
/// provides the scrollable surface (and the pull-to-refresh gesture), so
/// nesting another scrollable here would swallow the drag.
class _MessageContent extends StatelessWidget {
  const _MessageContent({
    required this.icon,
    required this.title,
    this.message,
  });

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.colorScheme.primary.withValues(alpha: 0.10),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.20),
                ),
              ),
              child: Icon(icon, size: 40, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
