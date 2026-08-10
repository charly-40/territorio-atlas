import 'client_service.dart';

class RouteOrderService {
  final ClientService _clientService;

  RouteOrderService({ClientService? clientService})
      : _clientService = clientService ?? ClientService();

  Future<void> normalizeRouteOrder(int route, int frequency) {
    return _clientService.normalizeRouteOrder(route, frequency);
  }

  Future<void> updateClientOrder(int clientId, int newOrder) {
    return _clientService.updateClientOrder(clientId, newOrder);
  }

  Future<void> updateRouteOrderFromVisit({
    required int route,
    required int frequency,
    required List<int> orderedClientIds,
  }) {
    return _clientService.updateRouteOrderFromVisit(
      route,
      frequency,
      orderedClientIds,
    );
  }
}
