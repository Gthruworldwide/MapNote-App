import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';

/// Reads a locally-stored tile for the requested coordinates, or returns
/// `null` when that tile is not available offline.
typedef OfflineTileReader =
    Uint8List? Function({
      required int zoom,
      required int x,
      required int y,
    });

/// Serves downloaded offline tiles first (checked through
/// `offline_map_provider.dart`), then falls back to the wrapped online OSM
/// provider for any tile that is missing locally.
///
/// The wrapper shares [online]'s headers map so the User-Agent injected by
/// `TileLayer` reaches the network requests made by the fallback provider.
class OfflineFirstTileProvider extends TileProvider {
  OfflineFirstTileProvider({
    required this.online,
    required this.readOfflineTile,
  }) : super(headers: online.headers);

  final TileProvider online;
  final OfflineTileReader readOfflineTile;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    try {
      final Uint8List? bytes = readOfflineTile(
        zoom: coordinates.z,
        x: coordinates.x,
        y: coordinates.y,
      );
      if (bytes != null && bytes.isNotEmpty) {
        return MemoryImage(bytes);
      }
    } catch (_) {
      // Offline storage unavailable or unreadable: fall through to the online
      // OSM source rather than breaking the map.
    }
    return online.getImage(coordinates, options);
  }

  @override
  void dispose() {
    online.dispose();
  }
}
