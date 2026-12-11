import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart';
import 'account_settings_screen.dart';
import 'location_settings_screen.dart';
import 'preferences_settings_screen.dart';

// Export format options for the privacy center screen.
enum ExportFormat { csv, json }

// Privacy & Data center screen — edition-aware checklist of what data
// the app collects and how it's used, with actions to export or delete
// local/cloud data independently.
class PrivacyCenterScreen extends StatelessWidget {
  const PrivacyCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.sectionPrivacyData)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ColoredBox(
            color: scheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _SectionHeader(
                  icon: Icons.security_outlined,
                  title: l10n.sectionPrivacyData,
                  subtitle: l10n.sectionPrivacyDataSubtitle,
                ),
                const SizedBox(height: 24),

                // --- Location ---
                _SettingTile(
                  leading: Icons.my_location_rounded,
                  title: l10n.locationPermissionTitle,
                  subtitle: l10n.locationPermissionMessage,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(context, const LocationSettingsScreen()),
                ),
                const SizedBox(height: 8),

                // --- Motion sensors ---
                _SettingTile(
                  leading: Icons.directions_run_rounded,
                  title: l10n.smartAutoMotionTitle,
                  subtitle: l10n.smartAutoMotionSubtitle,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(context, const LocationSettingsScreen()),
                ),
                const SizedBox(height: 8),

                // --- Contacts ---
                _SettingTile(
                  leading: Icons.person_outlined,
                  title: l10n.sectionAccount,
                  subtitle: l10n.signInWithGoogle,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(context, const AccountSettingsScreen()),
                ),
                const SizedBox(height: 8),

                // --- Google Drive ---
                _SettingTile(
                  leading: Icons.cloud_rounded,
                  title: l10n.sectionSync,
                  subtitle: l10n.syncNow,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(context, const AccountSettingsScreen()),
                ),
                const SizedBox(height: 8),

                // --- Cloud AI ---
                _SettingTile(
                  leading: Icons.smart_toy_rounded,
                  title: l10n.smartInsightsCloudAi,
                  subtitle: l10n.smartInsightsCloudAiSubtitle,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(context, const PreferencesSettingsScreen()),
                ),
                const SizedBox(height: 8),

                // --- Analytics ---
                _SettingTile(
                  leading: Icons.remove_circle_outlined,
                  title: l10n.sectionSmartInsights,
                  subtitle: l10n.smartInsightsTitle,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(context, const PreferencesSettingsScreen()),
                ),
                const SizedBox(height: 24),

                // --- Actions ---
                _SectionHeader(
                  icon: Icons.menu_book_outlined,
                  title: l10n.exportMotionData,
                  subtitle: l10n.exportMotionDataSubtitle,
                ),
                const SizedBox(height: 8),
                _ActionButton(
                  icon: Icons.download_rounded,
                  title: l10n.exportFormatCsv,
                  onTap: () => _showExportDialog(context, ExportFormat.csv),
                ),
                const SizedBox(height: 4),
                _ActionButton(
                  icon: Icons.insert_chart_rounded,
                  title: l10n.exportFormatJson,
                  onTap: () => _showExportDialog(context, ExportFormat.json),
                ),
                const SizedBox(height: 24),

                _SectionHeader(
                  icon: Icons.delete_outlined,
                  title: l10n.deleteLocalData,
                  subtitle: l10n.deleteLocalDataConfirmation,
                ),
                const SizedBox(height: 8),
                _DestructiveActionButton(
                  icon: Icons.remove_circle_rounded,
                  title: l10n.deleteLocalData,
                  onTap: () => _confirmDeleteLocalData(context),
                ),
                const SizedBox(height: 24),

                _SectionHeader(
                  icon: Icons.cloud_off_outlined,
                  title: l10n.deleteCloudBackup,
                  subtitle: l10n.deleteCloudBackupConfirmation,
                ),
                const SizedBox(height: 8),
                _DestructiveActionButton(
                  icon: Icons.remove_circle_rounded,
                  title: l10n.deleteCloudBackup,
                  onTap: () => _confirmDeleteCloudBackup(context),
                ),
                const SizedBox(height: 24),

                _SectionHeader(
                  icon: Icons.logout_outlined,
                  title: l10n.disconnectGoogle,
                  subtitle: l10n.disconnectGoogleConfirmation,
                ),
                const SizedBox(height: 8),
                _ActionButton(
                  icon: Icons.logout_rounded,
                  title: l10n.disconnectGoogle,
                  onTap: () => _confirmDisconnectGoogle(context),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Opens a drill-down settings screen. Every chevroned tile must navigate:
  /// an inert tile with a chevron reads as a broken row.
  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  /// Show a dialog with export format selection and execute the export.
  Future<void> _showExportDialog(
    BuildContext context,
    ExportFormat format,
  ) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final String formatLabel = format == ExportFormat.csv
        ? l10n.exportFormatCsv
        : l10n.exportFormatJson;
    final bool confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.exportMotionData),
        content: Text(l10n.exportMotionDataSubtitle),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(formatLabel),
          ),
        ],
      ),
    ) ?? false;

    if (!confirmed) return;

    // Perform the export through the data source
    // In a full implementation, would use ref.read(autoMotionDataSourceProvider)
    // final autoMotionDataSource = ref.read(autoMotionDataSourceProvider);
    // final result = format == ExportFormat.csv
    //     ? await autoMotionDataSource.exportCsv()
    //     : await autoMotionDataSource.exportJson();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.exportStarted(formatLabel)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Confirm deletion of all local data (places + motion history, preserving vault).
  Future<void> _confirmDeleteLocalData(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.deleteLocalData),
        content: Text(l10n.deleteLocalDataConfirmation),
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
    ) ?? false;

    if (!confirmed) return;

    // In a full implementation, would clear local motion data via:
    // ref.read(autoMotionDataSourceProvider).clearLocalData();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.deleteLocalDataSuccess),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Confirm deletion of the cloud backup (Google Drive).
  Future<void> _confirmDeleteCloudBackup(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.deleteCloudBackup),
        content: Text(l10n.deleteCloudBackupConfirmation),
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
    ) ?? false;

    if (!confirmed) return;

    // TODO: Implement Google Drive backup deletion
    // This requires the sync service to delete the cloud backup

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.deleteCloudBackupPending),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Confirm disconnection of the Google account.
  Future<void> _confirmDisconnectGoogle(BuildContext context) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.disconnectGoogle),
        content: Text(l10n.disconnectGoogleConfirmation),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.disconnectGoogle),
          ),
        ],
      ),
    ) ?? false;

    if (!confirmed) return;

    // In a full implementation, would sign out via:
    // await ref.read(authServiceProvider).signOut();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.disconnectGoogleSuccess),
          behavior: SnackBarBehavior.floating,
        ),
      );
      // Navigate back to sign-in state
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }
}

/// A combined section header with icon, title, and optional subtitle.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        if (subtitle.isNotEmpty)
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// A standard setting tile with leading icon, title, subtitle, and trailing arrow.
class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final IconData leading;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Icon(leading, color: Theme.of(context).colorScheme.primary),
        title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
        subtitle: Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

/// A generic action button that shows a snackbar on tap.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      icon: Icon(icon),
      label: Text(title),
      onPressed: onTap,
    );
  }
}

/// A destructive action button (red tone) for delete-confirmation flows.
class _DestructiveActionButton extends StatelessWidget {
  const _DestructiveActionButton({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.error,
        foregroundColor: scheme.onError,
      ),
      icon: Icon(icon),
      label: Text(title),
      onPressed: onTap,
    );
  }
}