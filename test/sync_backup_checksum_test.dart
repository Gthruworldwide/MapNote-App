import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'package:routenote/src/data/local/hive_database.dart';
import 'package:routenote/src/data/local/place_local_data_source.dart';
import 'package:routenote/src/data/local/settings_repository.dart';
import 'package:routenote/src/data/models/backup_data.dart';
import 'package:routenote/src/data/models/backup_validator.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/data/remote/auth_service.dart';
import 'package:routenote/src/data/remote/drive_service.dart';
import 'package:routenote/src/data/repositories/place_repository.dart';
import 'package:routenote/src/data/repositories/sync_repository.dart';
import 'package:routenote/src/providers/app_providers.dart';
import 'package:routenote/src/services/app_health_logger.dart';
import 'package:routenote/src/services/app_logger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

class _MemoryDataSource extends PlaceLocalDataSource {
  _MemoryDataSource(super.database);

  final Map<String, Place> store = <String, Place>{};

  @override
  Future<List<Place>> getAll() async =>
      store.values.where((Place p) => !p.isDeleted).toList();

  @override
  Future<List<Place>> getAllIncludingDeleted() async => store.values.toList();

  @override
  Future<Place?> getById(String id) async => store[id];

  @override
  Future<void> put(Place place) async {
    store[place.id] = place;
  }

  @override
  Future<void> applyMerged({
    required Iterable<Place> resolved,
    required Set<String> baselineIds,
  }) async {
    final Map<String, Place> entries = <String, Place>{
      for (final Place place in resolved) place.id: place,
    };
    for (final String id in store.keys.toSet().difference(baselineIds)) {
      entries.putIfAbsent(id, () => store[id]!);
    }
    store
      ..clear()
      ..addEntries(entries.entries);
  }
}

class _SignedInAuth implements AuthService {
  @override
  AuthUser? get currentUser => const AuthUser(id: 'u', email: 'u@example.test');
  @override
  bool get isSignedIn => true;
  @override
  Future<void> initialize() async {}
  @override
  Future<AuthUser?> signInSilently() async => currentUser;
  @override
  Future<AuthUser> signIn() async => currentUser!;
  @override
  Future<void> signOut() async {}
  @override
  Future<Map<String, String>?> authorizationHeaders({
    bool prompt = false,
  }) async => const <String, String>{};
}

class _ChecksumCorruptDrive implements DriveService {
  _ChecksumCorruptDrive(this.raw);

  final String raw;
  int uploads = 0;
  String? lastUploaded;

  @override
  Future<bool> backupExists() async => true;

  @override
  Future<DateTime?> remoteModifiedTime() async => null;

  @override
  Future<String?> downloadBackup() async => raw;

  @override
  Future<void> uploadBackup(String jsonContent) async {
    uploads++;
    lastUploaded = jsonContent;
  }

  @override
  Future<void> deleteAllBackups() async {}

  @override
  Future<int> countBackupFiles() async => 0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Box<dynamic> placesBox;
  late Box<dynamic> settingsBox;
  late _MemoryDataSource dataSource;
  late _ChecksumCorruptDrive drive;
  late ProviderContainer container;

  final DateTime stamp = DateTime.utc(2026, 11, 19, 12);
  Place place(String id, String name) => Place(
    id: id,
    name: name,
    notes: '',
    latitude: 30.0444,
    longitude: 31.2357,
    timestamp: stamp,
    updatedAt: stamp,
  );

  String corruptChecksumBackup(Place cloudPlace) {
    final Map<String, dynamic> decoded =
        jsonDecode(BackupData(places: <Place>[cloudPlace]).toRaw())
            as Map<String, dynamic>;
    final List<dynamic> places = decoded['places'] as List<dynamic>;
    (places.first as Map<String, dynamic>)['name'] = 'Tampered';
    return jsonEncode(decoded);
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sync_bad_checksum_');
    // `SyncController` reports the simulated failure through `AppLogger`,
    // which resolves `app_logs.txt` via `path_provider`. Without a handler the
    // plugin channel throws and the logger prints
    // "Failed to write log to file: ..." into the test output — noise that
    // hides real failures. Pointing it at the per-test temp dir keeps the
    // write successful, off the device, and cleaned up below.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (MethodCall call) async => tempDir.path,
        );
    Hive.init(tempDir.path);
    placesBox = await Hive.openBox<dynamic>('bad_checksum_places');
    settingsBox = await Hive.openBox<dynamic>('bad_checksum_settings');
    final HiveDatabase database = HiveDatabase(
      placesBox: placesBox,
      settingsBox: settingsBox,
    );
    dataSource = _MemoryDataSource(database);
    dataSource.store['local-1'] = place('local-1', 'Local place');
    drive = _ChecksumCorruptDrive(corruptChecksumBackup(place('p1', 'Cloud')));

    container = ProviderContainer(
      overrides: <Override>[
        hiveDatabaseProvider.overrideWithValue(database),
        settingsRepositoryProvider.overrideWithValue(
          SettingsRepository(settingsBox),
        ),
        placeRepositoryProvider.overrideWithValue(PlaceRepository(dataSource)),
        authServiceProvider.overrideWithValue(_SignedInAuth()),
        driveServiceProvider.overrideWithValue(drive),
        appHealthLoggerProvider.overrideWithValue(AppHealthLogger(null)),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    // `AppLogger.log` is fire-and-forget: awaiting a read drains its serialised
    // I/O chain, so no queued append can land after `tempDir` is deleted (which
    // would print the very warning this handler exists to remove).
    await AppLogger.readLogs();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await placesBox.close();
    await settingsBox.close();
    await tempDir.delete(recursive: true);
  });

  test(
    'bad checksum sync exposes stable error code and recovery replaces backup',
    () async {
      await container
          .read(syncControllerProvider.notifier)
          .syncNow(userInitiated: true);

      final SyncState failed = container.read(syncControllerProvider);
      expect(failed.status, SyncStatus.error);
      expect(failed.errorCode, BackupValidationException.badChecksum);
      expect(failed.error, contains('backup_bad_checksum'));
      expect(drive.uploads, 0);
      expect(dataSource.store.keys, contains('local-1'));

      await container
          .read(syncControllerProvider.notifier)
          .replaceCloudBackupWithLocal();

      final SyncState recovered = container.read(syncControllerProvider);
      expect(recovered.status, SyncStatus.success);
      expect(recovered.outcome, SyncOutcome.uploaded);
      expect(drive.uploads, 1);
      expect(drive.lastUploaded, isNotNull);
      final BackupEnvelope uploaded = parseBackupEnvelope(drive.lastUploaded!);
      expect(uploaded.places.map((Place p) => p.id), contains('local-1'));
    },
  );
}
