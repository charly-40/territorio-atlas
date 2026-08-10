import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:tracker_osm/dao/point_dao.dart';
import 'package:latlong2/latlong.dart';

class GuideService {
  static Future<List<Polyline>> buildGuidePolylines(
      List<int> sessionIds) async {
    final List<Polyline> lines = [];

    for (var id in sessionIds) {
      final raw = await PointDao().getRoutePointsRaw(id);

final points = raw
    .map((e) => LatLng(e['lat'] as double, e['lng'] as double))
    .toList();

      if (points.isNotEmpty) {
        lines.add(
          Polyline(
            points: points,
            color: const Color(0x990000FF), // azul semi-transparente
            strokeWidth: 4,
          ),
        );
      }
    }

    return lines;
  }
}