import 'package:latlong2/latlong.dart';
import '../controllers/map_controller.dart';
import '../services/client_repository.dart';
import '../services/client_service.dart';
import '../services/daily_tracking_service.dart';
import '../services/offline_map_service.dart';
import '../services/session_repository.dart';

class MapScreenInteractor {
  final MapControllerLogic logic;
  final ClientService _clientService = ClientService();
  final ClientRepository _clientRepository = ClientRepository();
  final SessionRepository _sessionRepository = SessionRepository();

  MapScreenInteractor(this.logic);

  Future<void> resetDailyVisits() async {
    await DailyTrackingService.clearDailyTracking();
    await logic.loadClients();
  }

  Future<void> loadClients() async {
    await logic.loadClients();
  }

  Future<void> selectRoute(int route) async {
    await logic.setActiveRoute(route);
  }

  Future<void> loadGuideSessions(List<int> sessions) async {
    await logic.loadGuideSessions(sessions);
  }

  Future<void> startSession(String name) async {
    await logic.startSession(name);
  }

  void resumeTracking() {
    logic.resumeTracking();
  }

  void pauseTracking() {
    logic.pauseTracking();
  }

  Future<void> manualVisit(Map<String, dynamic> client) async {
    await logic.manualVisit(client);
  }

  Future<void> downloadRouteMap(
    void Function(int progress, int total) onProgress,
  ) async {
    final route = logic.activeRoute;
    final frequency = logic.activeFrequency;
    if (route == null) {
      throw StateError('No active route selected');
    }

    await OfflineMapService.downloadRouteMap(route, onProgress, frequency);
  }

  Future<Map<String, dynamic>?> moveClient(int clientId, LatLng target) async {
    final oldClient = await _clientRepository.getClientById(clientId);
    if (oldClient == null) return null;

    await _clientService.updateClient(clientId, {
      'lat': target.latitude,
      'lng': target.longitude,
    });

    await logic.loadClients();

    final updated = logic.clients.where((c) => c['id'] == clientId).toList();
    if (updated.isNotEmpty) return updated.first;

    return await _clientRepository.getClientById(clientId);
  }

  Future<void> updateRouteOrderFromVisitedSession(
    int sessionId,
    int route,
    int frequency,
  ) async {
    final orderedIds = await _sessionRepository.getVisitedClientsOrdered(
      sessionId,
    );
    await _clientService.updateRouteOrderFromVisit(
      route,
      frequency,
      orderedIds,
    );
  }

  Future<void> deleteSession(int sessionId) async {
    await _sessionRepository.deleteSession(sessionId);
  }

  Future<List<Map<String, dynamic>>> getSessions() async {
    return await _sessionRepository.getGuideSessions(
      route: logic.activeRoute,
      frequency: logic.activeFrequency,
    );
  }
}
