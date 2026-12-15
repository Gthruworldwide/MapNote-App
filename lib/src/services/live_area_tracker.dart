import 'dart:async';
// ignore_for_file: prefer_initializing_formals

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce/hive.dart';

import '../core/utils/haversine.dart';
import '../core/utils/place_emoji_resolver.dart';
import '../data/models/live_area_state.dart';
import '../data/models/place.dart';
import 'area_resolver_service.dart';
import 'app_logger.dart';

class LiveAreaTracker {
  LiveAreaTracker({
    required Box<dynamic> box,
    required AreaResolverService areaResolver,
    MethodChannel? trackingChannel,
    DateTime Function()? now,
  })  : _box = box,
        _areaResolver = areaResolver,
        _trackingChannel = trackingChannel ??
            const MethodChannel('com.routenote.routenote/tracking'),
        _now = now ?? DateTime.now;

  static const String boxName = 'live_area_state';
  static const String stateKey = 'current';
  static const double resolveDistanceThresholdMeters = 150;
  static const double savedPlaceMatchMeters = 120;

  final Box<dynamic> _box;
  final AreaResolverService _areaResolver;
  final MethodChannel _trackingChannel;
  final DateTime Function() _now;

  final StreamController<LiveAreaState?> _changes =
      StreamController<LiveAreaState?>.broadcast();

  Stream<LiveAreaState?> get changes => _changes.stream;
  LiveAreaState? get state => LiveAreaState.fromMap(_box.get(stateKey));

  Future<void> dispose() => _changes.close();

  /// Handles a location fix. Resolves only when moved >= 150m or state is empty.
  Future<LiveAreaState?> handlePosition({
    required double latitude,
    required double longitude,
    required List<Place> places,
    bool forceResolve = false,
    String locale = 'en',
  }) async {
    final LiveAreaState? current = state;
    if (!forceResolve && current != null) {
      final double movedMeters = Haversine.distanceKm(
            current.latitude,
            current.longitude,
            latitude,
            longitude,
          ) *
          1000;
      if (movedMeters < resolveDistanceThresholdMeters) {
        return current;
      }
    }

    final DateTime now = _now().toUtc();
    final String areaName = await _areaResolver.resolve(
      lat: latitude,
      lon: longitude,
      locale: locale,
      savedPlaces: places,
    );
    final Place? matchedPlace = _matchSavedPlace(latitude: latitude, longitude: longitude, places: places);
    final String emoji = matchedPlace != null
        ? PlaceEmojiResolver.resolve(matchedPlace)
        : _emojiForArea(areaName);
    final String matchedName = matchedPlace?.name.trim() ?? '';
    final String resolvedName = matchedName.isNotEmpty
        ? matchedName
        : (areaName.trim().isEmpty ? 'Unknown area' : areaName.trim());

    final bool sameArea = current != null && _isSameArea(current,
        savedPlaceId: matchedPlace?.id, areaName: resolvedName);
    final LiveAreaState next = LiveAreaState(
      areaName: resolvedName,
      emoji: emoji,
      arrivedAt: sameArea ? current.arrivedAt : now,
      latitude: latitude,
      longitude: longitude,
      lastUpdatedAt: now,
      savedPlaceId: matchedPlace?.id,
    );

    await _box.put(stateKey, next.toMap());
    _changes.add(next);
    await _pushToNotification(next);
    return next;
  }

  @visibleForTesting
  static bool isSameArea(
    LiveAreaState current, {
    required String? savedPlaceId,
    required String areaName,
  }) {
    return _isSameArea(current, savedPlaceId: savedPlaceId, areaName: areaName);
  }

  static bool _isSameArea(
    LiveAreaState current, {
    required String? savedPlaceId,
    required String areaName,
  }) {
    if (current.savedPlaceId != null || savedPlaceId != null) {
      return current.savedPlaceId == savedPlaceId;
    }
    return _normalize(current.areaName) == _normalize(areaName);
  }

  static String _normalize(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  static Place? _matchSavedPlace({
    required double latitude,
    required double longitude,
    required List<Place> places,
  }) {
    Place? best;
    double bestMeters = double.infinity;
    for (final Place place in places) {
      if (place.isDeleted || place.isHidden) continue;
      final double meters =
          Haversine.distanceKm(latitude, longitude, place.latitude, place.longitude) * 1000;
      if (meters <= savedPlaceMatchMeters && meters < bestMeters) {
        best = place;
        bestMeters = meters;
      }
    }
    return best;
  }

  static String _emojiForArea(String areaName) {
    final String n = areaName.toLowerCase();
    if (n.contains('home') || n.contains('بيت') || n.contains('منزل')) return '🏠';
    return '📍';
  }

  Future<void> _pushToNotification(LiveAreaState next) async {
    try {
      await _trackingChannel.invokeMethod<bool>('updateForegroundNotification', <String, dynamic>{
        'title': '${next.emoji} ${next.areaName}',
        'text': '${next.emoji} ${next.areaName}',
      });
    } catch (e) {
      AppLogger.log(
        category: 'LIVE_AREA',
        message: 'Failed to update foreground notification area',
        level: LogLevel.warning,
        error: e,
      );
    }
  }
}




