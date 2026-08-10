import 'session_repository.dart';

class OperationalLearningService {
  final SessionRepository _sessionRepository;

  OperationalLearningService({SessionRepository? sessionRepository})
      : _sessionRepository = sessionRepository ?? SessionRepository();

  Future<List<int>> getVisitedSequence(int sessionId) {
    return _sessionRepository.getVisitedClientsOrdered(sessionId);
  }

  bool didBreakRouteOrder({
    required List<Map<String, dynamic>> clients,
    required List<int> visitedClientIds,
  }) {
    if (visitedClientIds.length < 2) return false;

    final orderMap = <int, int>{
      for (final client in clients)
        client['id'] as int: client['route_order'] as int? ?? 0,
    };

    for (var i = 0; i < visitedClientIds.length - 1; i++) {
      final currentOrder = orderMap[visitedClientIds[i]] ?? 0;
      final nextOrder = orderMap[visitedClientIds[i + 1]] ?? 0;

      if (nextOrder < currentOrder) return true;
    }

    return false;
  }

  List<int> buildRouteOrderProposal({
    required List<Map<String, dynamic>> clients,
    required List<int> visitedClientIds,
  }) {
    final existingIds = clients.map((client) => client['id'] as int).toSet();
    final proposal = <int>[];

    for (final clientId in visitedClientIds) {
      if (existingIds.contains(clientId) && !proposal.contains(clientId)) {
        proposal.add(clientId);
      }
    }

    final orderedClients = List<Map<String, dynamic>>.from(clients)
      ..sort(
        (a, b) => ((a['route_order'] as int?) ?? 0)
            .compareTo((b['route_order'] as int?) ?? 0),
      );

    for (final client in orderedClients) {
      final clientId = client['id'] as int;
      if (!proposal.contains(clientId)) proposal.add(clientId);
    }

    return proposal;
  }
}
