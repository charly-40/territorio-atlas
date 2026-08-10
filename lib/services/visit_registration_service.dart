import 'daily_tracking_service.dart';
import 'session_repository.dart';

class VisitRegistrationResult {
  final int clientId;
  final DateTime registeredAt;
  final bool wasAlreadyVisited;
  final List<int> visitedToday;

  const VisitRegistrationResult({
    required this.clientId,
    required this.registeredAt,
    required this.wasAlreadyVisited,
    required this.visitedToday,
  });

  bool get addedToVisitedToday => !wasAlreadyVisited;
}

class VisitRegistrationService {
  final SessionRepository _sessionRepository;

  VisitRegistrationService({SessionRepository? sessionRepository})
      : _sessionRepository = sessionRepository ?? SessionRepository();

  Future<VisitRegistrationResult> registerVisit({
    required int clientId,
    required int frequency,
    required List<int> visitedToday,
    int? sessionId,
  }) async {
    final registeredAt = DateTime.now();
    final alreadyVisited = visitedToday.contains(clientId);

    if (sessionId != null) {
      await _sessionRepository.registerVisit(
        sessionId,
        clientId,
        registeredAt: registeredAt,
      );
    }

    await DailyTrackingService.markVisited(
      frequency: frequency,
      clientId: clientId,
    );

    final updatedVisited = List<int>.from(visitedToday);
    if (!alreadyVisited) {
      updatedVisited.add(clientId);
    }

    return VisitRegistrationResult(
      clientId: clientId,
      registeredAt: registeredAt,
      wasAlreadyVisited: alreadyVisited,
      visitedToday: updatedVisited,
    );
  }
}
