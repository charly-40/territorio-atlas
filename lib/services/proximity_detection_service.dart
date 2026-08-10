import 'package:latlong2/latlong.dart';

class ProximityDetectionResult {
  final Map<String, dynamic>? client;
  final double? distanceMeters;

  const ProximityDetectionResult({
    required this.client,
    required this.distanceMeters,
  });

  bool get hasNearbyClient => client != null;
}

class ProximityCandidate {
  final Map<String, dynamic> client;
  final double distanceMeters;

  const ProximityCandidate({
    required this.client,
    required this.distanceMeters,
  });
}

class ProximityDetectionService {
  const ProximityDetectionService();

  ProximityDetectionResult findClosestClient({
    required LatLng position,
    required List<Map<String, dynamic>> clients,
    required List<int> excludedClientIds,
    required double radiusMeters,
  }) {
    Map<String, dynamic>? closest;
    double minDistance = double.infinity;

    for (final client in clients) {
      if (excludedClientIds.contains(client['id'])) continue;

      final distance = const Distance().as(
        LengthUnit.Meter,
        position,
        LatLng(client['lat'], client['lng']),
      );

      if (distance <= radiusMeters && distance < minDistance) {
        minDistance = distance;
        closest = client;
      }
    }

    return ProximityDetectionResult(
      client: closest,
      distanceMeters: closest == null ? null : minDistance,
    );
  }

  List<ProximityCandidate> findClientsWithinRadius({
    required LatLng position,
    required List<Map<String, dynamic>> clients,
    required List<int> excludedClientIds,
    required double radiusMeters,
  }) {
    final candidates = <ProximityCandidate>[];

    for (final client in clients) {
      if (excludedClientIds.contains(client['id'])) continue;

      final distance = const Distance().as(
        LengthUnit.Meter,
        position,
        LatLng(client['lat'], client['lng']),
      );

      if (distance <= radiusMeters) {
        candidates.add(
          ProximityCandidate(client: client, distanceMeters: distance),
        );
      }
    }

    candidates.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    return candidates;
  }
}
