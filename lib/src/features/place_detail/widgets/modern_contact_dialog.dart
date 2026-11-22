import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../admin/admin_approval_screen.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../data/models/place.dart';
import '../../../data/models/station_manager.dart';
import '../../../providers/app_providers.dart';

/// A modern contact dialog with 2 tabs: Import from team contacts and New Entry.
/// Supports role tagging (manager, supervisor, support, staff).
class ModernContactDialog extends StatefulWidget {
  const ModernContactDialog({super.key, required this.place});

  final Place place;

  @override
  State<ModernContactDialog> createState() => _ModernContactDialogState();
}

class _ModernContactDialogState extends State<ModernContactDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();
  final FocusNode _phoneFocusNode = FocusNode();

  /// Selected role tag ("supervisor code"). Stored with the contact so it
  /// survives a restart and appears on the Place Details screen.
  String _selectedRole = 'manager';

  static const List<String> _roles = <String>[
    'manager',
    'supervisor',
    'support',
    'staff',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    // Places display contacts from the real model fields
    // (displayName/phoneNumber and managers), not managerName/managerPhone.
    final String initialName =
        widget.place.displayName ?? widget.place.managerName ?? '';
    final String initialPhone = widget.place.phoneNumber ?? '';
    _nameController.text = initialName;
    _phoneController.text = initialPhone;
    if (widget.place.managers.isNotEmpty && initialPhone.isEmpty) {
      _phoneController.text = widget.place.managers.first.phone ?? '';
    }
    if (widget.place.managers.isNotEmpty &&
        widget.place.managers.first.role != null) {
      final String? existingRole = widget.place.managers.first.role;
      if (existingRole != null && _roles.contains(existingRole)) {
        _selectedRole = existingRole;
      }
    }
  }

  String _roleLabel(AppLocalizations l10n, String role) {
    switch (role) {
      case 'supervisor':
        return l10n.stationContactRoleSupervisor;
      case 'support':
        return l10n.stationContactRoleSupport;
      case 'staff':
        return l10n.stationContactRoleStaff;
      case 'manager':
      default:
        return l10n.stationContactRoleManager;
    }
  }

  /// Opens the native device contact picker. On Android the picker itself is
  /// permissionless when no properties are requested; asking for the phone
  /// property requires READ_CONTACTS, which is declared in the manifest. The
  /// extracted display name and first phone number are written straight into
  /// the live controllers so they are editable before confirming, and the
  /// stale "enter manually" hint is never shown when a name is present.
  Future<void> _pickPhoneContact() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    try {
      // Requesting additional properties on Android requires READ_CONTACTS.
      // When it is denied we still open the permissionless picker (name only)
      // so the user can at least fill the name and type the number manually.
      final PermissionStatus status = await FlutterContacts.permissions.request(
        PermissionType.read,
      );
      final bool canReadPhone =
          status == PermissionStatus.granted ||
          status == PermissionStatus.limited;

      final Contact? contact = await FlutterContacts.native.showPicker(
        properties: canReadPhone
            ? <ContactProperty>{ContactProperty.phone}
            : null,
      );
      if (!mounted || contact == null) return;
      if (!canReadPhone) {
        // The picker still works, but without READ_CONTACTS it cannot hand us
        // the number. Say so instead of leaving an unexplained empty field.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.stationContactPermissionSettings)),
        );
      }

      final String pickedName = (contact.displayName ?? '').trim();
      final String pickedPhone = contact.phones.isNotEmpty
          ? contact.phones.first.number.trim()
          : '';

      setState(() {
        if (pickedName.isNotEmpty) {
          _nameController.text = pickedName;
        }
        if (pickedPhone.isNotEmpty) {
          _phoneController.text = pickedPhone;
        }
      });

      // Move to the manual-entry tab so the user can review/edit the picked
      // values. Do NOT show "please enter name manually": we already have the
      // real name from the picker (or the field was pre-filled).
      _tabController.animateTo(1);
      if (pickedName.isNotEmpty) {
        _phoneFocusNode.requestFocus();
      } else {
        _nameFocusNode.requestFocus();
      }
    } on PlatformException catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.stationContactPermissionSettings)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.stationContactPermissionSettings)),
      );
    }
  }

  Future<void> _submitContact() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Always validate the ACTUAL live controller values. There is no cached
    // manual-name variable: a name typed manually or filled from the contact
    // picker is treated identically.
    final String name = _nameController.text.trim();
    final String phone = _phoneController.text.trim();

    if (name.isEmpty || phone.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.stationContactNameAndPhoneRequired)),
        );
      }
      return;
    }

    final ProviderContainer container = ProviderScope.containerOf(context);
    final bool isAdmin = container.read(adminSession);
    // Station admin is not shipped in this branch. Never reach Firestore (not
    // even for a "pending" proposal) when the build does not grant it.
    final bool allowFirestore = container
        .read(editionCapabilitiesProvider)
        .allowFirebaseStationAdmin;

    try {
      final placeRepository = container.read(placeRepositoryProvider);

      // Preserve all existing managers. A place may still carry its first
      // contact only in the legacy displayName/phoneNumber fields; migrate it
      // into the list before adding, otherwise that contact disappears from
      // Place Details the moment the second one is saved.
      final List<StationManager> updatedManagers = List<StationManager>.from(
        widget.place.managers,
      );
      final String legacyName = widget.place.displayName?.trim() ?? '';
      if (updatedManagers.isEmpty && legacyName.isNotEmpty) {
        updatedManagers.add(
          StationManager(
            name: legacyName,
            phone: widget.place.phoneNumber?.trim(),
          ),
        );
      }

      // Dedupe by (name, phone), but keep an intentional role edit: replacing
      // the existing record with the same identity and the new role avoids a
      // silent "saved" toast that actually discarded the user's change.
      final StationManager newManager = StationManager(
        name: name,
        phone: phone,
        role: _selectedRole,
      );
      final int duplicateIndex = updatedManagers.indexWhere(
        (StationManager m) => StationManager.isDuplicate(newManager, m),
      );
      if (duplicateIndex >= 0) {
        updatedManagers[duplicateIndex] = newManager;
      } else {
        updatedManagers.add(newManager);
      }

      final Place updatedPlace = widget.place.copyWith(
        displayName: (widget.place.displayName?.isNotEmpty ?? false)
            ? widget.place.displayName
            : name,
        phoneNumber: (widget.place.phoneNumber?.isNotEmpty ?? false)
            ? widget.place.phoneNumber
            : phone,
        managers: updatedManagers,
      );

      // Persist locally FIRST. This is the source of truth and must survive a
      // restart even when there is no network. saveLocalEdit also stamps a
      // fresh revision for the offline sync merger.
      await placeRepository.saveLocalEdit(updatedPlace);

      // Refresh placesProvider immediately so the new row appears in Place
      // Details without needing to navigate away and back.
      container.invalidate(placesProvider);

      // The station catalogue is keyed by place id in its own box. Keep it in
      // step with the authoritative places record; the on-device copy is the
      // source of truth and must survive a restart with no network. Best effort
      // only — never let a station-index write block the dialog.
      unawaited(_mirrorStationLocally(updatedPlace, container));

      // Best-effort remote mirror. The app is offline-first: a slow or failed
      // Firestore call must never delay the local save, dialog dismissal or UI
      // refresh. All values are captured before the async gap so no BuildContext
      // is read after it. Gated by the build capability: an automotion-only
      // binary must never open a Firestore client for station admin.
      if (allowFirestore) {
        unawaited(
          _syncContactToFirestore(
            stationId: widget.place.id,
            stationName: widget.place.name,
            name: name,
            phone: phone,
            role: _selectedRole,
            isAdmin: isAdmin,
          ),
        );
      }

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAdmin
                  ? l10n.stationContactSaved
                  : l10n.stationContactProposalSent,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.stationContactSaveError(e.toString()))),
        );
      }
    }
  }

  /// Keeps the dedicated station box in step with the authoritative places
  /// record. Failures are swallowed: the places box is the source of truth and
  /// a stale station index is repaired by the next catalogue merge.
  Future<void> _mirrorStationLocally(
    Place place,
    ProviderContainer container,
  ) async {
    try {
      final Place? saved = await container
          .read(placeRepositoryProvider)
          .getById(place.id);
      await container
          .read(hiveDatabaseProvider)
          .stationBox
          .put(place.id, (saved ?? place).toMap());
    } catch (_) {
      // Offline-first: never fail a visible local edit over an index mirror.
    }
  }

  /// Fire-and-forget mirror of the locally saved contact to Firestore. Errors
  /// are swallowed because the Hive copy is authoritative; the admin approval
  /// workflow is eventually consistent when the device is back online.
  Future<void> _syncContactToFirestore({
    required String stationId,
    required String stationName,
    required String name,
    required String phone,
    required String role,
    required bool isAdmin,
  }) async {
    try {
      final FirebaseFirestore firestore = FirebaseFirestore.instance;
      if (isAdmin) {
        await firestore
            .collection('master_stations')
            .doc(stationId)
            .set(<String, dynamic>{
              'stationId': stationId,
              'managerName': name,
              'managerPhone': phone,
              'managerRole': role,
              'status': 'approved',
              'timestamp': FieldValue.serverTimestamp(),
            });
      }

      // Standardized payload (top-level + proposedData parity) so
      // AdminApprovalScreen renders details without "Incomplete proposal".
      await firestore.collection('pending_updates').add(<String, dynamic>{
        'stationId': stationId,
        'stationName': stationName,
        'type': 'contact_update',
        'managerName': name,
        'managerPhone': phone,
        'managerRole': role,
        'proposedData': <String, dynamic>{
          'stationId': stationId,
          'stationName': stationName,
          'managerName': name,
          'managerPhone': phone,
          'managerRole': role,
          'displayName': name,
          'phoneNumber': phone,
        },
        'status': isAdmin ? 'approved' : 'pending',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Offline-first: local Hive copy is authoritative; ignore remote errors.
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _nameFocusNode.dispose();
    _phoneFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final EdgeInsets viewInsets = MediaQuery.viewInsetsOf(context);
    final double availableHeight =
        MediaQuery.sizeOf(context).height - viewInsets.bottom - 96;
    final double maxBodyHeight = availableHeight.clamp(
      220.0,
      MediaQuery.sizeOf(context).height * 0.72,
    );

    return AlertDialog(
      title: Text(l10n.stationContactDialogTitle),
      scrollable: false,
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      content: SizedBox(
        width: double.maxFinite,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxBodyHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TabBar(
                controller: _tabController,
                tabs: <Widget>[
                  Tab(text: l10n.stationContactImportTab),
                  Tab(text: l10n.stationContactNewEntryTab),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: TabBarView(
                  controller: _tabController,
                  children: <Widget>[
                    _buildImportTab(l10n),
                    _buildNewEntryTab(l10n),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Actions pinned at the bottom of the dialog layout.
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _submitContact,
                    child: Text(l10n.confirm),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: const <Widget>[],
    );
  }

  Widget _buildImportTab(AppLocalizations l10n) {
    // There is no server-backed team directory in this offline-first build, so
    // the only import source is the device address book. Offer it here instead
    // of leaving a dead-end tab; the picker jumps to the editable form.
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ElevatedButton.icon(
            icon: const Icon(Icons.contacts),
            label: Text(l10n.stationContactChooseFromPhone),
            onPressed: _pickPhoneContact,
          ),
          const SizedBox(height: 12),
          Text(l10n.stationContactNoTeamContacts, textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildNewEntryTab(AppLocalizations l10n) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Device contacts import button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.contacts),
              label: Text(l10n.stationContactChooseFromPhone),
              onPressed: _pickPhoneContact,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            focusNode: _nameFocusNode,
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _phoneFocusNode.requestFocus(),
            decoration: InputDecoration(
              labelText: l10n.stationContactFullName,
              hintText: l10n.stationContactFullName,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneController,
            focusNode: _phoneFocusNode,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.stationContactPhone,
              hintText: l10n.stationContactPhone,
              suffixIcon: IconButton(
                icon: const Icon(Icons.contacts_outlined),
                tooltip: l10n.stationContactChooseFromPhone,
                onPressed: _pickPhoneContact,
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _selectedRole,
            decoration: InputDecoration(labelText: l10n.stationContactRole),
            items: _roles
                .map(
                  (String role) => DropdownMenuItem<String>(
                    value: role,
                    child: Text(_roleLabel(l10n, role)),
                  ),
                )
                .toList(),
            onChanged: (String? value) {
              if (value != null) {
                setState(() => _selectedRole = value);
              }
            },
          ),
        ],
      ),
    );
  }
}
