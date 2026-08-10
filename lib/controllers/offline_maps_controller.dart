import 'package:flutter/material.dart';

import '../services/offline_map_service.dart';

class OfflineMapsController extends ChangeNotifier {
  bool downloading = false;

  int progress = 0;
  int total = 0;

  Future<void> downloadRouteMap(int route) async {
    downloading = true;
    progress = 0;
    total = 0;

    notifyListeners();

    await OfflineMapService.downloadRouteMap(route, (downloaded, totalTiles) {
      progress = downloaded;
      total = totalTiles;

      notifyListeners();
    });

    downloading = false;

    notifyListeners();
  }
}
