import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:hive_ce/hive.dart';
import 'package:routenote/src/data/models/place.dart';
import 'package:routenote/src/services/area_resolver_service.dart';

Place _place(String name, double lat, double lon) => Place(
      id: name,
      name: name,
      notes: '',
      latitude: lat,
      longitude: lon,
      timestamp: DateTime.utc(2026, 1, 1),
    );

void main() {
  late Directory tempDir;
  late Box<dynamic> box;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('mapnote_area_resolver');
    Hive.init(tempDir.path);
    box = await Hive.openBox<dynamic>('area_name_cache_test');
  });

  tearDown(() async {
    await box.close();
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true).catchError((_) => tempDir);
  });

  test('uses saved place within 200m (tier 1)', () async {
    final service = AreaResolverService(
      cacheBox: box,
      geocode: (_, _) async => throw Exception('should not geocode'),
    );
    final name = await service.resolve(
      lat: 30.0444,
      lon: 31.2357,
      locale: 'en',
      savedPlaces: [_place('Cairo Tower', 30.0445, 31.2358)],
    );
    expect(name, 'Cairo Tower');
  });

  test('uses hive cache (tier 2)', () async {
    final key = AreaResolverService.gridKey(30.0444, 31.2357, 'en');
    await box.put(key, 'Zamalek, Cairo');
    final service = AreaResolverService(
      cacheBox: box,
      geocode: (_, _) async => throw Exception('should not geocode'),
    );
    final name = await service.resolve(lat: 30.0444, lon: 31.2357, locale: 'en');
    expect(name, 'Zamalek, Cairo');
  });

  test('uses native geocoding and caches result (tier 3)', () async {
    var calls = 0;
    final service = AreaResolverService(
      cacheBox: box,
      geocode: (_, _) async {
        calls++;
        return const [
          geo.Placemark(
            subLocality: 'Abbassia',
            locality: 'Cairo',
            subAdministrativeArea: 'Cairo Governorate',
            administrativeArea: 'Cairo Governorate',
            country: 'Egypt',
          ),
        ];
      },
    );
    final name = await service.resolve(lat: 30.07, lon: 31.28, locale: 'ar');
    expect(name, 'Abbassia, Cairo');
    expect(calls, 1);

    // second call should hit cache
    final name2 = await service.resolve(lat: 30.07, lon: 31.28, locale: 'ar');
    expect(name2, 'Abbassia, Cairo');
    expect(calls, 1);
  });

  test('falls back to Plus Code when geocoding fails (tier 4)', () async {
    final service = AreaResolverService(
      cacheBox: box,
      geocode: (_, _) async => throw Exception('offline'),
    );
    final name = await service.resolve(lat: 30.0444, lon: 31.2357, locale: 'en');
    expect(name, contains('+')); // Plus Code
  });

  test('formats placemark with subLocality fallback', () {
    const mark = geo.Placemark(subLocality: 'Dokki', locality: 'Giza');
    expect(AreaResolverService.formatPlacemark([mark]), 'Dokki, Giza');
  });
}
