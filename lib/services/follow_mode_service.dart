import 'package:latlong2/latlong.dart';
import 'proximity_detection_service.dart';

class FollowModeScanResult {
  final Map<String, dynamic>? selectedClient;
  final bool shouldRegister;
  final double? distanceMeters;
  final int elapsedSeconds;

  const FollowModeScanResult({
    this.selectedClient,
    this.shouldRegister = false,
    this.distanceMeters,
    this.elapsedSeconds = 0,
  });
}

class _NearbyEvidence {
  DateTime firstSeen;
  DateTime lastSeen;
  int hits;
  double bestDistance;
  Map<String, dynamic> client;

  _NearbyEvidence({
    required this.firstSeen,
    required this.lastSeen,
    required this.hits,
    required this.bestDistance,
    required this.client,
  });

  void addHit({
    required DateTime seenAt,
    required double distanceMeters,
    required Map<String, dynamic> seenClient,
  }) {
    lastSeen = seenAt;
    hits++;
    client = seenClient;
    if (distanceMeters < bestDistance) {
      bestDistance = distanceMeters;
    }
  }
}

class FollowModeService {
  final Map<int, _NearbyEvidence> _nearbyEvidence = {};
  final ProximityDetectionService _proximityDetectionService;

  FollowModeService({ProximityDetectionService? proximityDetectionService})
      : _proximityDetectionService =
            proximityDetectionService ?? const ProximityDetectionService();

  static const double _scanRadius = 35;
  static const double _confirmRadius = 24;
  static const int _minDwellSeconds = 7;
  static const int _minHits = 2;
  static const int _staleSeconds = 18;

  void _resetNearbyState() {
    _nearbyEvidence.clear();
  }

  Future<FollowModeScanResult> processLocation({
    required LatLng newPos,
    required List<Map<String, dynamic>> clients,
    required List<int> registeredClientIds,
  }) async {
    final now = DateTime.now();
    final candidates = _proximityDetectionService.findClientsWithinRadius(
      position: newPos,
      clients: clients,
      excludedClientIds: registeredClientIds,
      radiusMeters: _scanRadius,
    );
    _nearbyEvidence.removeWhere((clientId, evidence) {
      final isRegistered = registeredClientIds.contains(clientId);
      final isStale =
          now.difference(evidence.lastSeen).inSeconds > _staleSeconds;
      return isRegistered || isStale;
    });

    if (candidates.isEmpty) {
      if (_nearbyEvidence.isEmpty) {
        _resetNearbyState();
      }
      return const FollowModeScanResult();
    }

    for (final candidate in candidates) {
      final clientId = candidate.client['id'] as int;
      final evidence = _nearbyEvidence[clientId];
      if (evidence == null) {
        _nearbyEvidence[clientId] = _NearbyEvidence(
          firstSeen: now,
          lastSeen: now,
          hits: 1,
          bestDistance: candidate.distanceMeters,
          client: candidate.client,
        );
      } else {
        evidence.addHit(
          seenAt: now,
          distanceMeters: candidate.distanceMeters,
          seenClient: candidate.client,
        );
      }
    }

    final ready = candidates.where((candidate) {
      final clientId = candidate.client['id'] as int;
      final evidence = _nearbyEvidence[clientId];
      if (evidence == null) return false;

      final dwellSeconds = now.difference(evidence.firstSeen).inSeconds;
      return evidence.hits >= _minHits &&
          dwellSeconds >= _minDwellSeconds &&
          evidence.bestDistance <= _confirmRadius;
    }).toList();

    if (ready.isNotEmpty) {
      final selected = ready.first;
      final selectedId = selected.client['id'] as int;
      final evidence = _nearbyEvidence[selectedId]!;
      final dwellSeconds = now.difference(evidence.firstSeen).inSeconds;

      _nearbyEvidence.remove(selectedId);

      return FollowModeScanResult(
        selectedClient: selected.client,
        shouldRegister: true,
        distanceMeters: selected.distanceMeters,
        elapsedSeconds: dwellSeconds,
      );
    }

    final closest = candidates.first;
    final closestId = closest.client['id'] as int;
    final evidence = _nearbyEvidence[closestId];
    final dwellSeconds = evidence == null
        ? 0
        : now.difference(evidence.firstSeen).inSeconds;

    return FollowModeScanResult(
      selectedClient: closest.client,
      distanceMeters: closest.distanceMeters,
      elapsedSeconds: dwellSeconds,
    );
  }
}
