import 'package:flutter/material.dart';
import '../dao/client_dao.dart';
import '../services/client_service.dart';
import '../services/operation_context_service.dart';

class ClientsOrderedController extends ChangeNotifier {
  bool loading = true;
  List<Map<String, dynamic>> clients = [];
  int? frequencyFilter;
  int? routeFilter;
  String? lastError;

  Future<void> loadClients() async {
    loading = true;
    notifyListeners();

    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;
    final data = route != null && frequency != null
        ? await ClientDao().getOrderedClientsByOperation(
            route: route,
            frequency: frequency,
          )
        : await ClientDao().getOrderedClients();
    clients = data.map((e) => Map<String, dynamic>.from(e)).toList();

    loading = false;
    notifyListeners();
  }

  List<Map<String, dynamic>> get visibleClients {
    return clients
        .where((c) {
          if (frequencyFilter != null && c['frequency'] != frequencyFilter) {
            return false;
          }
          if (routeFilter != null && c['route'] != routeFilter) {
            return false;
          }
          return true;
        })
        .map((c) => Map<String, dynamic>.from(c))
        .toList()
      ..sort((a, b) {
        final routeA = a['route'] as int? ?? 0;
        final routeB = b['route'] as int? ?? 0;
        final routeOrder = routeA.compareTo(routeB);
        if (routeOrder != 0) return routeOrder;

        final freqA = a['frequency'] as int? ?? 0;
        final freqB = b['frequency'] as int? ?? 0;
        final freqOrder = freqA.compareTo(freqB);
        if (freqOrder != 0) return freqOrder;

        final orderA = a['route_order'] as int? ?? 0;
        final orderB = b['route_order'] as int? ?? 0;
        return orderA.compareTo(orderB);
      });
  }

  List<int> get routes {
    final uniqueRoutes = clients
        .map((c) => c['route'] as int?)
        .where((route) => route != null)
        .cast<int>()
        .toSet()
        .toList();
    uniqueRoutes.sort();
    return uniqueRoutes;
  }

  void setFrequencyFilter(int? value) {
    frequencyFilter = value;
    notifyListeners();
  }

  void setRouteFilter(int? value) {
    routeFilter = value;
    notifyListeners();
  }

  Future<bool> deleteClient(Map<String, dynamic> client) async {
    lastError = null;
    try {
      await ClientService().deleteClient(client['id']);

      final frecuencia = client['frequency'];
      final ruta = client['route'];

      final restantes = clients
          .where(
            (c) => c['frequency'] == frecuencia &&
                c['route'] == ruta &&
                c['id'] != client['id'],
          )
          .toList();

      restantes.sort(
        (a, b) => (a['route_order'] as int).compareTo(b['route_order'] as int),
      );

      for (int i = 0; i < restantes.length; i++) {
        restantes[i]['route_order'] = i + 1;
        await ClientService().updateClientOrder(
          restantes[i]['id'],
          restantes[i]['route_order'],
        );
      }

      await loadClients();
      return true;
    } catch (error) {
      lastError = 'No se pudo eliminar el cliente';
      debugPrint('ClientsOrderedController.deleteClient error: $error');
      return false;
    }
  }

  Future<void> deleteAllClients() async {
    if (OperationContextService.hasContext) {
      for (final client in clients) {
        await ClientService().deleteClient(client['id']);
      }
    } else {
      await ClientDao().deleteAllClients();
    }
    await loadClients();
  }

  Future<bool> reorderClient(int oldIndex, int newIndex) async {
    lastError = null;

    final visible = visibleClients;
    if (visible.isEmpty || oldIndex < 0 || oldIndex >= visible.length) {
      lastError = 'No se pudo determinar el cliente a mover';
      return false;
    }

    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0) newIndex = 0;
    if (newIndex >= visible.length) newIndex = visible.length - 1;

    final movedClient = visible[oldIndex];
    final route = movedClient['route'];
    final frequency = movedClient['frequency'];

    final groupIndexes = <int>[];
    for (int i = 0; i < visible.length; i++) {
      final client = visible[i];
      if (client['route'] == route && client['frequency'] == frequency) {
        groupIndexes.add(i);
      }
    }

    if (groupIndexes.isEmpty) {
      lastError = 'No se encontró el grupo del cliente';
      return false;
    }

    final groupStart = groupIndexes.first;
    final groupEnd = groupIndexes.last;

    if (newIndex < groupStart || newIndex > groupEnd) {
      lastError = 'Solo puedes reordenar dentro de la misma ruta y frecuencia';
      return false;
    }

    final newOrder = (newIndex - groupStart) + 1;

    try {
      await ClientService().updateClientOrder(movedClient['id'], newOrder);
      await loadClients();
      return true;
    } catch (error) {
      lastError = 'No se pudo actualizar el orden';
      debugPrint('ClientsOrderedController.reorderClient error: $error');
      return false;
    }
  }

  String freqText(int? f) {
    switch (f) {
      case 1:
        return 'Diario';
      case 2:
        return 'L-M-V';
      case 3:
        return 'M-J-S';
      case 4:
        return 'L-J';
      case 5:
        return 'M-V';
      case 6:
        return 'M-S';
      default:
        return 'Sin asignar';
    }
  }

  Color freqColor(int? f) {
    switch (f) {
      case 1:
        return Colors.black;
      case 2:
        return Colors.green;
      case 3:
        return Colors.orange;
      case 4:
        return Colors.blue;
      case 5:
        return Colors.yellow.shade700;
      case 6:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }
}
