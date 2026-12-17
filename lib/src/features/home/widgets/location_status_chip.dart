import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/app_providers.dart';
import '../../../services/location_service.dart';

/// A compact, tappable indicator shown while location access is missing or
/// degraded. Uses 3-state semantic coloring:
/// - **Green**: working properly with no issues.
/// - **Red**: required/missing or not working.
/// - **Orange**: permission granted, but the feature/service is not working/active.
///
/// Tapping it takes the user straight to the relevant OS surface: the system
/// location settings (GPS off), this app's settings (permission blocked), or
/// the runtime permission dialog. It renders nothing while location is ready.
class LocationStatusChip extends ConsumerWidget {
  const LocationStatusChip({super.key, this.padding});

  /// Optional outer padding. Defaults to the list gutter used on the home tab.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LocationStatus? status = ref.watch(locationStatusProvider).value;
    if (status == null || !status.needsAction) {
      return const SizedBox.shrink();
    }

    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool serviceDisabled = !status.serviceEnabled;
    final bool permanentlyDenied =
        status.permission == LocationPermission.deniedForever;
    // permission is never null (enum), so the following checks are safe.
    final bool permissionGrantedButInactive =
        status.permission != LocationPermission.denied &&
        status.permission != LocationPermission.deniedForever &&
        !status.serviceEnabled;

    // Determine the 3-state color and label.
    final Color statusColor;
    final String statusLabel;
    final IconData statusIcon;

    if (serviceDisabled) {
      // Red: required/missing or not working (services disabled).
      statusColor = scheme.error;
      statusLabel = l10n.locationChipServiceOff;
      statusIcon = Icons.location_disabled_outlined;
    } else if (permanentlyDenied) {
      // Red: required/missing or not working (permanently denied).
      statusColor = scheme.error;
      statusLabel = l10n.locationChipDeniedForever;
      statusIcon = Icons.block_outlined;
    } else if (permissionGrantedButInactive) {
      // Orange: permission granted, but the feature/service is not working/active.
      statusColor = AppColors.statusWarning;
      statusLabel =
          l10n.locationChipPermissionDenied; // reused as "granted but inactive"
      statusIcon = Icons.location_off_outlined;
    } else {
      // Green: working properly with no issues.
      statusColor = scheme.onSurface;
      statusLabel =
          l10n.locationChipPermissionDenied; // fallback, should not reach here
      statusIcon = Icons.check_circle_outlined;
    }

    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ActionChip(
          avatar: Icon(statusIcon, size: 18, color: statusColor),
          label: Text(statusLabel),
          backgroundColor: _getChipBackgroundColor(scheme, statusColor),
          labelStyle: theme.textTheme.labelLarge?.copyWith(color: statusColor),
          side: BorderSide.none,
          onPressed: () =>
              ref.read(locationStatusProvider.notifier).requestAccessFromUser(),
        ),
      ),
    );
  }

  Color _getChipBackgroundColor(ColorScheme scheme, Color statusColor) {
    // If the status color is on-surface (green), use surface for contrast.
    // If it's error/red, use errorContainer. If it's orange, use a light orange.
    if (statusColor == scheme.onSurface || statusColor == scheme.error) {
      return scheme.errorContainer;
    }
    // Orange status: use a light amber background.
    return AppColors.statusWarningSurface;
  }
}
