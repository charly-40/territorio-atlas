import 'package:flutter/material.dart';

class MapScreenViewState extends ChangeNotifier {
  bool moveClientMode = false;
  int? movingClientId;
  List<int> availableRoutes = [];
  int? selectedRoute;
  List<Map<String, dynamic>> availableSessions = [];
  int downloadProgress = 0;
  int downloadTotal = 0;
  bool downloadingMap = false;

  bool get hasRoutes => availableRoutes.isNotEmpty;
  bool get hasGuideSessions => availableSessions.isNotEmpty;

  void setAvailableRoutes(List<int> routes) {
    availableRoutes = routes;

    if (selectedRoute == null || !availableRoutes.contains(selectedRoute)) {
      selectedRoute = availableRoutes.isNotEmpty ? availableRoutes.first : null;
    }

    notifyListeners();
  }

  void setSelectedRoute(int? route) {
    selectedRoute = route;
    notifyListeners();
  }

  void setAvailableSessions(List<Map<String, dynamic>> sessions) {
    availableSessions = sessions;
    notifyListeners();
  }

  void setDownloadProgress(int progress, int total) {
    downloadProgress = progress;
    downloadTotal = total;
    notifyListeners();
  }

  void setDownloadingMap(bool downloading) {
    downloadingMap = downloading;
    notifyListeners();
  }

  void startMoveClient(int clientId) {
    moveClientMode = true;
    movingClientId = clientId;
    notifyListeners();
  }

  void stopMoveClient() {
    moveClientMode = false;
    movingClientId = null;
    notifyListeners();
  }
}
