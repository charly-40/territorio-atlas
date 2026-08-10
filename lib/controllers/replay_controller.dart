import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../dao/point_dao.dart';

class ReplayController extends ChangeNotifier {
  final int sessionId;
  bool loading = true;
  List<LatLng> routePoints = [];

  ReplayController(this.sessionId);

  Future<void> loadRoute() async {
    loading = true;
    notifyListeners();

    final raw = await PointDao().getRoutePointsRaw(sessionId);
    routePoints = raw
        .map((e) => LatLng(e['lat'] as double, e['lng'] as double))
        .toList();

    loading = false;
    notifyListeners();
  }
}
