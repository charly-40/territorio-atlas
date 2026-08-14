import 'package:latlong2/latlong.dart';
import 'package:tracker_osm/dao/point_dao.dart';
import 'package:tracker_osm/dao/session_dao.dart';

class SessionRepository {
  final SessionDao _dao = SessionDao();
  final PointDao _pointDao = PointDao();

  Future<Map<String, dynamic>?> getActiveSession({
    int? route,
    int? frequency,
  }) async {
    return await _dao.getActiveSession(route: route, frequency: frequency);
  }

  Future<Map<String, dynamic>?> getActiveTrackingSession({
    int? route,
    int? frequency,
  }) async {
    return await _dao.getActiveSession(
      route: route,
      frequency: frequency,
      kind: SessionDao.kindTracking,
    );
  }

  Future<int> insertSession(String name, {int? route, int? frequency}) async {
    return await _dao.insertSession(
      DateTime.now().toIso8601String(),
      name: name,
      route: route,
      frequency: frequency,
    );
  }

  Future<int> insertGuideSession(
    String name, {
    int? route,
    int? frequency,
  }) async {
    return await _dao.insertSession(
      DateTime.now().toIso8601String(),
      name: name,
      route: route,
      frequency: frequency,
      kind: SessionDao.kindGuide,
    );
  }

  Future<int> insertTrackingSession(
    String name, {
    int? route,
    int? frequency,
  }) async {
    return await _dao.insertSession(
      DateTime.now().toIso8601String(),
      name: name,
      route: route,
      frequency: frequency,
      kind: SessionDao.kindTracking,
    );
  }

  Future<void> closeSession(int sessionId) async {
    await _dao.closeSession(sessionId, DateTime.now().toIso8601String());
  }

  Future<List<int>> getVisitedClientIds(int sessionId) async {
    return await _dao.getVisitedClientIds(sessionId);
  }

  Future<void> registerVisit(
    int sessionId,
    int clientId, {
    DateTime? registeredAt,
  }) async {
    await _dao.registerVisit(
      sessionId,
      clientId,
      (registeredAt ?? DateTime.now()).toIso8601String(),
    );
  }

  Future<void> insertPoint(int sessionId, LatLng position) async {
    await _pointDao.insertPoint(
      sessionId,
      position.latitude,
      position.longitude,
      DateTime.now().toIso8601String(),
    );
  }

  Future<List<int>> getVisitedClientsOrdered(int sessionId) async {
    return await _dao.getVisitedClientsOrdered(sessionId);
  }

  Future<List<Map<String, dynamic>>> getSessions({
    int? route,
    int? frequency,
  }) async {
    return await _dao.getSessions(route: route, frequency: frequency);
  }

  Future<List<Map<String, dynamic>>> getGuideSessions({
    int? route,
    int? frequency,
  }) async {
    return await _dao.getGuideSessions(route: route, frequency: frequency);
  }

  Future<List<Map<String, dynamic>>> getTrackingSessions({
    int? route,
    int? frequency,
  }) async {
    return await _dao.getTrackingSessions(route: route, frequency: frequency);
  }

  Future<void> deleteSession(int sessionId) async {
    await _dao.deleteSession(sessionId);
  }
}
