import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// The single OpenStreetMap raster template used by every map preview in the
/// app. No API key, no third-party basemap proxy, no watermark.
const String kOsmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Sent as part of the `User-Agent` header by flutter_map, as required by the
/// OSM tile usage policy.
const String kOsmUserAgentPackageName = 'com.routenote.routenote';

/// Invert-and-tone-down matrix that turns bright OSM raster tiles into an
/// AMOLED-friendly dark basemap. Keeping it here (instead of pulling a dark
/// Carto layer) means light and dark modes share one tile source.
const List<double> kDarkMapColorMatrix = <double>[
  -0.9, 0, 0, 0, 230,
  0, -0.9, 0, 0, 230,
  0, 0, -0.9, 0, 230,
  0, 0, 0, 1, 0,
];

/// The dark-mode tile filter shared by every OSM map surface.
const ColorFilter kDarkMapColorFilter = ColorFilter.matrix(kDarkMapColorMatrix);

/// Builds the shared OpenStreetMap [TileLayer], wrapped in the dark-mode
/// [ColorFiltered] matrix when the surrounding theme is dark.
///
/// The provider is injected (via `routeTileProviderProvider`) so tests and the
/// offline-first wrapper decide how tiles are served, never this widget.
Widget buildOsmTileLayer({
  required TileProvider tileProvider,
  required bool isDark,
  Key? key,
}) {
  final Widget tileLayer = TileLayer(
    key: key,
    urlTemplate: kOsmTileUrl,
    userAgentPackageName: kOsmUserAgentPackageName,
    tileProvider: tileProvider,
  );
  if (!isDark) return tileLayer;
  return ColorFiltered(
    colorFilter: kDarkMapColorFilter,
    child: tileLayer,
  );
}
