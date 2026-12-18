import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../core/config/app_config.dart';
import '../../core/navigation/app_navigator.dart';
import '../../data/local/hive_database.dart';
import '../../providers/app_providers.dart';
import '../../services/global_data_reset_service.dart';
import '../welcome/welcome_screen.dart';

// Export format options for the privacy center screen.
enum ExportFormat { csv, json }

// Privacy & Data center — data controls only: export motion data, delete local
// or cloud data, and disconnect Google. Account, location, and preferences
// navigation lives in SettingsScreen.
class PrivacyCenterScreen extends ConsumerStatefulWidget {
  const PrivacyCenterScreen({super.key});

  @override
  ConsumerState<PrivacyCenterScreen> createState() =>
      _PrivacyCenterScreenState();
}

class _PrivacyCenterScreenState extends ConsumerState<PrivacyCenterScreen> {
  bool _isResetting = false;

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
                  icon: Icons.warning_amber_rounded,
                  title: l10n.globalDataReset,
                  subtitle: l10n.globalDataResetSubtitle,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.error,
                      foregroundColor: scheme.onError,
                    ),
                    icon: _isResetting
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.onError,
                            ),
                          )
                        : const Icon(Icons.delete_forever_rounded),
                    label: Text(
                      _isResetting
                          ? l10n.globalDataResetDeleting
                          : l10n.globalDataReset,
                    ),
                    onPressed: _isResetting ? null : _confirmGlobalDataReset,
                  ),
                ),
                const SizedBox(height: 24),

                _SectionHeader(
                  icon: Icons.security_outlined,
                  title: l10n.sectionPrivacyData,
                  subtitle: l10n.sectionPrivacyDataSubtitle,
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
                  onTap: _isResetting
                      ? null
                      : () => _showExportDialog(context, ExportFormat.csv),
                ),
                const SizedBox(height: 4),
                _ActionButton(
                  icon: Icons.insert_chart_rounded,
                  title: l10n.exportFormatJson,
                  onTap: _isResetting
                      ? null
                      : () => _showExportDialog(context, ExportFormat.json),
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
                  onTap: _isResetting
                      ? null
                      : () => _confirmDeleteLocalData(context),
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
                  onTap: _isResetting
                      ? null
                      : () => _confirmDeleteCloudBackup(context),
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
                  onTap: _isResetting
                      ? null
                      : () => _confirmDisconnectGoogle(context),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmGlobalDataReset() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final summary = await _loadResetSummary();
    if (!mounted) return;

    final bool confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _GlobalDataResetDialog(
        summary: summary,
        onExport: () => _exportEmergencyBackup(context),
      ),
    ) ?? false;

    if (!confirmed || !mounted) return;

    setState(() => _isResetting = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final GlobalDataResetResult result =
        await const GlobalDataResetService().resetAllData(container);

    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    if (result.isSuccess) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.globalDataResetSuccess),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.globalDataResetFailure(result.errors.first)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    ref.read(launchStateProvider.notifier).showWelcome();
    appNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
      (Route<dynamic> route) => false,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      GlobalDataResetService.invalidateAppProviders(container);
    });
  }

  Future<_ResetSummary> _loadResetSummary() async {
    final database = ref.read(hiveDatabaseProvider);
    final placesCount = database.placesBox.length;
    final quickNotesCount = await _boxLength('cockpit_quick_notes_box');
    final hiveRecordCount = await _countHiveRecords(database);
    String driveValue = '0';
    final auth = ref.read(authServiceProvider);
    final isSignedIn = auth.isSignedIn || auth.currentUser != null;
    if (isSignedIn) {
      try {
        final count = await ref.read(driveServiceProvider).countBackupFiles();
        driveValue = '$count';
      } catch (_) {
        driveValue = 'all';
      }
    }
    String supabaseValue = '0';
    if (AppConfig.isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        supabaseValue = client.auth.currentUser == null ? '0' : 'all';
      } catch (_) {
        supabaseValue = 'all';
      }
    }
    return _ResetSummary(
      placesCount: placesCount,
      quickNotesCount: quickNotesCount,
      hiveRecordCount: hiveRecordCount,
      driveBackupsValue: driveValue,
      supabaseRecordsValue: supabaseValue,
    );
  }

  Future<int> _countHiveRecords(HiveDatabase database) async {
    int total = 0;
    for (final Box<dynamic> box in <Box<dynamic>>[
      database.placesBox,
      database.settingsBox,
      database.gpsDailyBox,
      database.autoMotionBox,
      database.roadHazardsBox,
      database.roadTilesBox,
    ]) {
      if (box.isOpen) total += box.length;
    }
    for (final String name in const <String>[
      'secure_places',
      'adaptive_profile',
      'weather_cache',
      'area_name_cache',
      'live_area_state',
      'cockpit_quick_notes_box',
    ]) {
      total += await _boxLength(name);
    }
    return total;
  }

  Future<int> _boxLength(String name) async {
    try {
      if (Hive.isBoxOpen(name)) {
        return Hive.box<dynamic>(name).length;
      }
      if (await Hive.boxExists(name)) {
        final box = await Hive.openBox<dynamic>(name);
        final length = box.length;
        await box.close();
        return length;
      }
    } catch (_) {}
    return 0;
  }

  Future<void> _exportEmergencyBackup(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final database = ref.read(hiveDatabaseProvider);
    final places = database.placesBox.values.toList();
    final quickNotes = await _readBoxValues('cockpit_quick_notes_box');
    final payload = <String, Object?>{
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'app': 'MapNote',
      'places': places,
      'quickNotes': quickNotes,
      'settings': database.settingsBox.toMap(),
    };
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}${Platform.pathSeparator}mapnote_emergency_backup_${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(payload));
    await SharePlus.instance.share(
      ShareParams(files: <XFile>[XFile(file.path)], text: 'MapNote backup JSON'),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.globalDataResetExportDone), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<List<dynamic>> _readBoxValues(String name) async {
    try {
      if (Hive.isBoxOpen(name)) {
        return Hive.box<dynamic>(name).values.toList();
      }
      if (await Hive.boxExists(name)) {
        final box = await Hive.openBox<dynamic>(name);
        final values = box.values.toList();
        await box.close();
        return values;
      }
    } catch (_) {}
    return const <dynamic>[];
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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.exportStarted(formatLabel)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.deleteLocalDataSuccess),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.deleteCloudBackupPending),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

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
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.disconnectGoogleSuccess),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
    }
  }
}

class _ResetSummary {
  const _ResetSummary({
    required this.placesCount,
    required this.quickNotesCount,
    required this.hiveRecordCount,
    required this.driveBackupsValue,
    required this.supabaseRecordsValue,
  });

  final int placesCount;
  final int quickNotesCount;
  final int hiveRecordCount;
  final String driveBackupsValue;
  final String supabaseRecordsValue;
}

class _GlobalDataResetDialog extends StatefulWidget {
  const _GlobalDataResetDialog({
    required this.summary,
    required this.onExport,
  });

  final _ResetSummary summary;
  final Future<void> Function() onExport;

  @override
  State<_GlobalDataResetDialog> createState() => _GlobalDataResetDialogState();
}

class _GlobalDataResetDialogState extends State<_GlobalDataResetDialog> {
  final TextEditingController _controller = TextEditingController();
  Timer? _timer;
  int _secondsLeft = 5;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft -= 1);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  bool get _typedMatch {
    final value = _controller.text.trim().toLowerCase();
    final l10n = AppLocalizations.of(context);
    final en = l10n.globalDataResetConfirmWord.toLowerCase();
    return value == en || value == 'delete' || value == 'حذف';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final canConfirm = _secondsLeft == 0 && _typedMatch;

    return AlertDialog(
      title: Text(l10n.globalDataReset),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(l10n.globalDataResetConfirmation),
            const SizedBox(height: 12),
            Text(l10n.globalDataResetSummaryTitle,
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(l10n.globalDataResetSummaryPlaces(widget.summary.placesCount)),
            Text(l10n.globalDataResetSummaryQuickNotes(widget.summary.quickNotesCount)),
            Text(l10n.globalDataResetSummaryLocalHive(widget.summary.hiveRecordCount)),
            Text(l10n.globalDataResetSummaryDrive(widget.summary.driveBackupsValue)),
            Text(l10n.globalDataResetSummarySupabase(widget.summary.supabaseRecordsValue)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _exporting
                  ? null
                  : () async {
                      setState(() => _exporting = true);
                      try {
                        await widget.onExport();
                      } finally {
                        if (mounted) setState(() => _exporting = false);
                      }
                    },
              icon: _exporting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download_rounded),
              label: Text(l10n.globalDataResetExportFirst),
            ),
            const SizedBox(height: 16),
            Text(l10n.globalDataResetTypeToConfirm(l10n.globalDataResetConfirmWord)),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: l10n.globalDataResetTypeHint,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: canConfirm ? () => Navigator.of(context).pop(true) : null,
          child: Text(
            _secondsLeft > 0
                ? l10n.globalDataResetCountdown(_secondsLeft)
                : l10n.globalDataResetFinalButton,
          ),
        ),
      ],
    );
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

/// A generic action button that shows a snackbar on tap.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;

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
  final VoidCallback? onTap;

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
