import 'package:flutter/foundation.dart';

import 'tile_math_service.dart';
import 'tile_download_service.dart';
import 'package:tracker_osm/dao/client_dao.dart';
import 'operation_context_service.dart';

class OfflineMapService {
  static Future<TileDeletionResult> deleteOfflineMaps() {
    return TileDownloadService.deleteOfflineTiles();
  }

  /// Descarga el mapa completo de una ruta
  static Future<void> downloadRouteMap(
    int route,
    Function(int downloaded, int total)? onProgress,
    [int? frequency]
  ) async {
    final activeFrequency = frequency ?? OperationContextService.activeFrequency;
    final clients = activeFrequency != null
        ? await ClientDao().getClientsByRouteAndFrequency(route, activeFrequency)
        : await ClientDao().getClientsByRoute(route);

    if (clients.isEmpty) {
      debugPrint("downloadRouteMap: no hay clientes en la ruta $route");
      return;
    }

    double latMin = clients.first['lat'];
    double latMax = clients.first['lat'];
    double lngMin = clients.first['lng'];
    double lngMax = clients.first['lng'];

    /// calcular bounding box de todos los clientes
    for (final c in clients) {
      final lat = c['lat'];
      final lng = c['lng'];

      if (lat < latMin) latMin = lat;
      if (lat > latMax) latMax = lat;

      if (lng < lngMin) lngMin = lng;
      if (lng > lngMax) lngMax = lng;
    }

    /// margen para evitar mapa recortado
    const margin = 0.002;

    latMin -= margin;
    latMax += margin;
    lngMin -= margin;
    lngMax += margin;

    debugPrint(
      "downloadRouteMap: bbox latMin=$latMin latMax=$latMax lngMin=$lngMin lngMax=$lngMax",
    );

    /// generar tiles necesarios
    final Set<String> uniqueTiles = {};
    final List<AtlasTile> tiles = [];

    for (final c in clients) {
      final lat = c['lat'];
      final lng = c['lng'];

      const double radius = 0.0015;

      final latMin = lat - radius;
      final latMax = lat + radius;
      final lngMin = lng - radius;
      final lngMax = lng + radius;

      final localTiles = TileMathService.generateTilesForBoundingBox(
        latMin,
        latMax,
        lngMin,
        lngMax,
        [14, 15, 16, 17, 18, 19],
      );

      for (final t in localTiles) {
        final key = "${t.z}_${t.x}_${t.y}";

        if (!uniqueTiles.contains(key)) {
          uniqueTiles.add(key);
          tiles.add(t);
        }
      }
    }

    debugPrint("downloadRouteMap: tiles a descargar = ${tiles.length}");
    int downloaded = 0;
    final total = tiles.length;

    /// descargar tiles
    const batchSize = 100;

    for (int i = 0; i < tiles.length; i += batchSize) {
      final batch = tiles.skip(i).take(batchSize);

      await Future.wait(
        batch.map((tile) async {
          if (await TileDownloadService.tileExists(tile)) {
            downloaded++;

            if (onProgress != null) {
              onProgress(downloaded, total);
            }

            return;
          }

          await TileDownloadService.downloadTile(tile);

          downloaded++;

          if (onProgress != null) {
            onProgress(downloaded, total);
          }
        }),
      );
    }

    debugPrint("downloadRouteMap: descarga completada para ruta $route");
  }

  static Future<void> downloadAllRoutesMaps() async {
    final clients = await ClientDao().getClients();

    if (clients.isEmpty) return;

    final routes = clients.map((c) => c['route'] as int).toSet().toList()
      ..sort();

    debugPrint("downloadAllRoutesMaps: rutas detectadas = $routes");

    for (final route in routes) {
      debugPrint("downloadAllRoutesMaps: descargando ruta $route");

      await downloadRouteMap(route, null);
    }

    debugPrint("downloadAllRoutesMaps: descarga completa");
  }
}
