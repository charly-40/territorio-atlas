import 'package:tracker_osm/dao/client_dao.dart';

class ClientRepository {
  final ClientDao _dao = ClientDao();

  Future<List<Map<String, dynamic>>> getClients() async {
    return await _dao.getClients();
  }

  Future<List<Map<String, dynamic>>> getClientsByRoute(int route) async {
    return await _dao.getClientsByRoute(route);
  }

  Future<List<Map<String, dynamic>>> getClientsByOperation({
    required int route,
    required int frequency,
  }) async {
    return await _dao.getClientsByOperation(
      route: route,
      frequency: frequency,
    );
  }

  Future<Map<String, dynamic>?> getClientById(int clientId) async {
    return await _dao.getClientById(clientId);
  }
}
