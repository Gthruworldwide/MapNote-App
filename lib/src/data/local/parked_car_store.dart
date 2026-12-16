import 'package:hive_ce/hive.dart';

/// Where the car was last left, persisted for the AutoMotion dashboard's
/// "walk back to your parked car" readout.
class ParkedCar {
  const ParkedCar({
    required this.latitude,
    required this.longitude,
    required this.parkedAt,
    this.areaName,
  });

  final double latitude;
  final double longitude;
  final DateTime parkedAt;
  final String? areaName;

  Map<String, Object?> toMap() => <String, Object?>{
    'latitude': latitude,
    'longitude': longitude,
    'parkedAt': parkedAt.toIso8601String(),
    if (areaName != null) 'areaName': areaName,
  };

  static ParkedCar? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Object? lat = raw['latitude'];
    final Object? lon = raw['longitude'];
    final Object? at = raw['parkedAt'];
    if (lat is! num || lon is! num || at is! String) return null;
    final DateTime? parkedAt = DateTime.tryParse(at);
    if (parkedAt == null) return null;
    final Object? name = raw['areaName'];
    return ParkedCar(
      latitude: lat.toDouble(),
      longitude: lon.toDouble(),
      parkedAt: parkedAt,
      areaName: name is String && name.isNotEmpty ? name : null,
    );
  }
}

/// Storage contract for the parked-car record.
abstract class ParkedCarStore {
  Future<ParkedCar?> load();
  Future<void> save(ParkedCar car);
  Future<void> clear();
}

/// Hive-backed store writing one JSON-compatible map under [key].
///
/// The key is deliberately not a date: there is only one "currently parked"
/// car, and it survives midnight/reopen like any other preference.
class HiveParkedCarStore implements ParkedCarStore {
  HiveParkedCarStore(this._box);

  final Box<dynamic> _box;

  static const String key = 'parked_car';

  @override
  Future<ParkedCar?> load() async => ParkedCar.fromMap(_box.get(key));

  @override
  Future<void> save(ParkedCar car) async {
    await _box.put(key, car.toMap());
    await _box.flush();
  }

  @override
  Future<void> clear() async {
    await _box.delete(key);
    await _box.flush();
  }
}

/// Volatile store for tests / devices without a Hive box wired in.
class InMemoryParkedCarStore implements ParkedCarStore {
  ParkedCar? _car;

  @override
  Future<ParkedCar?> load() async => _car;

  @override
  Future<void> save(ParkedCar car) async => _car = car;

  @override
  Future<void> clear() async => _car = null;
}
