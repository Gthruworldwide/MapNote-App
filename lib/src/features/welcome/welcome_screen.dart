import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../automotion/driver_cockpit_screen.dart';
import '../home/home_screen.dart';

/// Welcome / authentication gate shown on first launch or after a global reset.
///
/// There is deliberately **no skip path**: the only ways out of this screen are
/// a successful Google sign-in or exiting the app. The Android back gesture is
/// intercepted by [PopScope] and also exits instead of popping.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  /// The screens opened once authentication succeeds, in stack order.
  ///
  /// The AutoMotion edition lands on the driver cockpit, with the home screen
  /// underneath so closing the cockpit returns somewhere sensible. The Work
  /// edition lands on the home screen only. Exposed for tests so the routing
  /// decision is verifiable without pumping the heavy destination screens.
  @visibleForTesting
  static List<Widget> postAuthScreens({required bool automotion}) => <Widget>[
        const HomeScreen(),
        if (automotion) const DriverCockpitScreen(),
      ];

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _busy = false;
  String? _error;

  /// Leaves the app. Used by the secondary button and by the back gesture.
  void _exitApp() {
    SystemNavigator.pop();
  }

  /// Heuristic offline classification for a sign-in failure.
  ///
  /// There is no connectivity package in the app, so the only evidence is the
  /// thrown error itself: a socket/host-lookup failure or the plugin's
  /// `networkError` code. Imports of `dart:io` are avoided on purpose so the
  /// widget stays platform-agnostic; `SocketException.toString()` carries the
  /// same words.
  bool _looksOffline(Object error) {
    final String text = error.toString().toLowerCase();
    return text.contains('networkerror') ||
        text.contains('socket') ||
        text.contains('host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('offline') ||
        text.contains('no internet');
  }

  Future<void> _signIn() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).signIn();
      // The gate only opens after a real account is established: the first
      // launch flag is cleared here, never from a skip/guest action.
      await ref.read(settingsRepositoryProvider).setFirstLaunch(false);
      ref.read(launchStateProvider.notifier).completeWelcome();
      if (!mounted) return;
      _openPostAuth();
    } catch (error) {
      if (!mounted) return;
      final AppLocalizations l10n = AppLocalizations.of(context);
      setState(() {
        _error = _looksOffline(error)
            ? l10n.welcomeAuthOffline
            : l10n.welcomeAuthFailed;
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _openPostAuth() {
    final NavigatorState navigator = Navigator.of(context);
    final List<Widget> screens = WelcomeScreen.postAuthScreens(
      automotion: ref.read(automotionAvailableProvider),
    );
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/home'),
        builder: (_) => screens.first,
      ),
      (Route<dynamic> route) => false,
    );
    for (final Widget screen in screens.skip(1)) {
      navigator.push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/driver-cockpit'),
          builder: (_) => screen,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final bool isAutoMotionEdition = ref.watch(automotionAvailableProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _exitApp();
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(24, 24, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _WelcomeEmblem(
                              isAutoMotionEdition: isAutoMotionEdition,
                            ),
                            const SizedBox(height: 28),
                            Text(
                              isAutoMotionEdition
                                  ? l10n.welcomeEditionAutoMotion
                                  : l10n.welcomeEditionWork,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              isAutoMotionEdition
                                  ? l10n.welcomeEditionAutoMotionSubtitle
                                  : l10n.welcomeEditionWorkSubtitle,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 32),
                            ..._featureRows(l10n, isAutoMotionEdition),
                            const SizedBox(height: 32),
                            _buildSignInButton(l10n),
                            if (_error != null) ...<Widget>[
                              const SizedBox(height: 12),
                              _buildErrorBanner(theme, _error!),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: TextButton(
                    key: const Key('welcomeExitButton'),
                    onPressed: _exitApp,
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurfaceVariant,
                    ),
                    child: Text(l10n.welcomeExitApp),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _featureRows(
    AppLocalizations l10n,
    bool isAutoMotionEdition,
  ) {
    if (isAutoMotionEdition) {
      return <Widget>[
        _WelcomeFeature(
          icon: Icons.warning_amber_rounded,
          label: l10n.welcomeFeatureBumpDetection,
        ),
        _WelcomeFeature(
          icon: Icons.record_voice_over_outlined,
          label: l10n.welcomeFeatureVoiceRadar,
        ),
        _WelcomeFeature(
          icon: Icons.cloud_done_outlined,
          label: l10n.welcomeFeatureSecureSync,
        ),
      ];
    }
    return <Widget>[
      _WelcomeFeature(
        icon: Icons.bookmark_add_outlined,
        label: l10n.welcomeFeatureSavePlaces,
      ),
      _WelcomeFeature(
        icon: Icons.offline_bolt_outlined,
        label: l10n.welcomeFeatureOfflineFirst,
      ),
      _WelcomeFeature(
        icon: Icons.cloud_done_outlined,
        label: l10n.welcomeFeatureSecureSync,
      ),
    ];
  }

  Widget _buildSignInButton(AppLocalizations l10n) {
    final ThemeData theme = Theme.of(context);
    return FilledButton(
      key: const Key('welcomeSignInButton'),
      onPressed: _busy ? null : _signIn,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (_busy)
            SizedBox(
              key: const Key('welcomeSignInProgress'),
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: theme.colorScheme.onSurface,
              ),
            )
          else
            const Icon(Icons.login, size: 20),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              l10n.signInWithGoogle,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(ThemeData theme, String message) {
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      key: const Key('welcomeAuthError'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppRadii.row),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline, size: 18, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Brand emblem shown above the title: a radar badge for AutoMotion, a place
/// pin for the Work edition.
class _WelcomeEmblem extends StatelessWidget {
  const _WelcomeEmblem({required this.isAutoMotionEdition});

  final bool isAutoMotionEdition;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.primaryContainer,
          border: Border.all(
            color: scheme.primary.withValues(alpha: 0.25),
            width: 1.5,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.18),
              blurRadius: 24,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Icon(
          isAutoMotionEdition ? Icons.radar : Icons.place_outlined,
          size: 44,
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

/// One icon-led value bullet.
class _WelcomeFeature extends StatelessWidget {
  const _WelcomeFeature({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(AppRadii.row),
            ),
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(label, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
