import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:hive_ce/hive.dart';

import '../core/utils/plus_code.dart';
import '../data/models/place.dart';

/// Resolves a coordinate into a human-readable area/neighborhood label with a
/// zero-network, offline-first strategy:
/// 1. Saved place within 200m (Hive, instant)
/// 2. Hive geo-cache keyed by ~500m grid + locale
/// 3. Native platform geocoder (`geocoding` package) + cache result
/// 4. Plus Code fallback (offline, no permission)
class AreaResolverService {
  AreaResolverService({
    Box<dynamic>? cacheBox,
    Future<List<geo.Placemark>> Function(double lat, double lon)? geocode,
  })  : _geocode = geocode ?? _defaultGeocode {
    _cacheBox = cacheBox;
  }

  static Future<List<geo.Placemark>> _defaultGeocode(double lat, double lon) {
    return geo.Geocoding().placemarkFromCoordinates(lat, lon);
  }

  static const String cacheBoxName = 'area_name_cache';
  static const double savedPlaceRadiusMeters = 200;
  static const double _gridDegrees = 0.005; // ~500m

  Box<dynamic>? _cacheBox;
  final Map<String, String> _memoryCache = <String, String>{};
  final Future<List<geo.Placemark>> Function(double lat, double lon) _geocode;

  /// Grid key rounded to ~500m for stable cache hits.
  static String gridKey(double lat, double lon, String locale) {
    final double gLat = (lat / _gridDegrees).round() * _gridDegrees;
    final double gLon = (lon / _gridDegrees).round() * _gridDegrees;
    return '${gLat.toStringAsFixed(3)}|${gLon.toStringAsFixed(3)}|$locale';
  }

  /// Resolves [lat],[lon] to a display name. [savedPlaces] are checked first.
  Future<String> resolve({
    required double lat,
    required double lon,
    required String locale,
    List<Place> savedPlaces = const <Place>[],
  }) async {
    // Tier 1: nearby saved place.
    for (final Place p in savedPlaces) {
      final double m = _distanceMeters(lat, lon, p.latitude, p.longitude);
      if (m <= savedPlaceRadiusMeters) {
        final String name = p.name.trim();
        if (name.isNotEmpty) return name;
      }
    }

    final String key = gridKey(lat, lon, locale);

    // Tier 2: Hive cache.
    final dynamic cached = _cacheBox?.get(key) ?? _memoryCache[key];
    if (cached is String && cached.trim().isNotEmpty) {
      return cached.trim();
    }

    // Tier 3: native geocoder.
    try {
      final List<geo.Placemark> marks = await _geocode(lat, lon);
      final String? label = _formatPlacemark(marks);
      if (label != null && label.trim().isNotEmpty) {
        final String v = label.trim();
        if (_cacheBox != null) {
          await _cacheBox!.put(key, v);
        } else {
          _memoryCache[key] = v;
        }
        return v;
      }
    } catch (e) {
      debugPrint('[AreaResolver] geocode failed: $e');
    }

    // Tier 4: Plus Code fallback.
    return _plusCodeFallback(lat, lon);
  }

  /// Formats the cleanest neighborhood/district label from placemarks.
  static String? formatPlacemark(List<geo.Placemark> marks) => _formatPlacemark(marks);

  static String? _formatPlacemark(List<geo.Placemark> marks) {
    if (marks.isEmpty) return null;
    final geo.Placemark p = marks.first;
    final String? subLocality = _clean(p.subLocality);
    final String? locality = _clean(p.locality);
    final String? subAdmin = _clean(p.subAdministrativeArea);
    final String? admin = _clean(p.administrativeArea);
    final String? thoroughfare = _clean(p.thoroughfare);

    // Prefer neighborhood/district + city for clarity.
    if (subLocality != null && locality != null && subLocality != locality) {
      return '$subLocality, $locality';
    }
    if (subLocality != null) return subLocality;
    if (locality != null && subAdmin != null && locality != subAdmin) {
      // e.g. "6th of October, Giza" style
      return '$locality, $subAdmin';
    }
    if (locality != null) return locality;
    if (thoroughfare != null && subAdmin != null) return '$thoroughfare, $subAdmin';
    if (thoroughfare != null) return thoroughfare;
    if (subAdmin != null) return subAdmin;
    if (admin != null) return admin;
    final String? country = _clean(p.country);
    return country;
  }

  static String? _clean(String? v) {
    if (v == null) return null;
    final String t = v.trim();
    if (t.isEmpty) return null;
    // Ignore purely numeric/plus-code-like noise.
    if (RegExp(r'^[0-9+\-., ]+$').hasMatch(t)) return null;
    return t;
  }

  static String _plusCodeFallback(double lat, double lon) {
    try {
      final String code = PlusCode.encode(lat, lon);
      return code;
    } catch (_) {
      return '${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}';
    }
  }

  static double distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    return _distanceMeters(lat1, lon1, lat2, lon2);
  }

  static double _distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    // Haversine (meters). Lightweight, no dependency.
    const double r = 6371000;
    final double dLat = _deg(lat2 - lat1);
    final double dLon = _deg(lon2 - lon1);
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg(lat1)) *
            math.cos(_deg(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _deg(double d) => d * math.pi / 180;
}
