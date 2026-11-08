import 'package:flutter/material.dart';

import '../services/offline_map_service.dart';
import '../services/tile_download_service.dart';

class OfflineMapsController extends ChangeNotifier {
  bool downloading = false;
  bool deleting = false;
  bool busy = false;

  int progress = 0;
  int total = 0;
  int? installedTileCount;

  Future<void> refreshOfflineTileCount() async {
    installedTileCount = (await TileDownloadService.getExistingTiles()).length;
    notifyListeners();
  }

  Future<void> downloadRouteMap(int route) async {
    if (busy) return;

    busy = true;
    downloading = true;
    progress = 0;
    total = 0;

    notifyListeners();

    try {
      await OfflineMapService.downloadRouteMap(route, (downloaded, totalTiles) {
        progress = downloaded;
        total = totalTiles;

        notifyListeners();
      });
    } finally {
      downloading = false;
      busy = false;
      installedTileCount =
          (await TileDownloadService.getExistingTiles()).length;
      notifyListeners();
    }
  }

  Future<TileDeletionResult?> deleteOfflineMaps() async {
    if (busy) return null;

    busy = true;
    deleting = true;
    progress = 0;
    total = 0;
    notifyListeners();

    try {
      return await OfflineMapService.deleteOfflineMaps();
    } finally {
      deleting = false;
      busy = false;
      installedTileCount =
          (await TileDownloadService.getExistingTiles()).length;
      notifyListeners();
    }
  }
}
