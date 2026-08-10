import 'dart:math';

/// Representa un tile del mapa OSM
class AtlasTile {
  final int x;
  final int y;
  final int z;

  AtlasTile({required this.x, required this.y, required this.z});
}

/// Servicio matemático para convertir coordenadas en tiles
class TileMathService {
  /// Convierte lat/lng a coordenadas de tile
  static Point<int> latLngToTile(double lat, double lng, int zoom) {
    final latRad = lat * pi / 180;

    final n = pow(2, zoom);

    final x = ((lng + 180.0) / 360.0 * n).floor();

    final y = ((1 - log(tan(latRad) + 1 / cos(latRad)) / pi) / 2 * n).floor();

    return Point(x, y);
  }

  /// Genera todos los tiles necesarios dentro de un bounding box
  static List<AtlasTile> generateTilesForBoundingBox(
    double latMin,
    double latMax,
    double lngMin,
    double lngMax,
    List<int> zoomLevels,
  ) {
    final List<AtlasTile> tiles = [];

    for (final zoom in zoomLevels) {
      final topLeft = latLngToTile(latMax, lngMin, zoom);
      final bottomRight = latLngToTile(latMin, lngMax, zoom);

      final minX = topLeft.x;
      final maxX = bottomRight.x;

      final minY = topLeft.y;
      final maxY = bottomRight.y;

      for (int x = minX; x <= maxX; x++) {
        for (int y = minY; y <= maxY; y++) {
          tiles.add(AtlasTile(x: x, y: y, z: zoom));
        }
      }
    }

    return tiles;
  }
}
