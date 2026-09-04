import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../services/client_service.dart';
import '../dao/client_dao.dart';
import '../db/database_helper.dart';
import '../services/operation_context_service.dart';
import '../services/ta_client_observation_service.dart';

class AddClientController extends ChangeNotifier {
  final ClientService _clientService;
  final TaClientObservationService _taObservationService;

  bool saving = false;
  bool manualRoute = false;
  int? selectedRoute;
  int? frequency;
  bool fridge = false;
  bool display = false;
  bool cooler = false;
  bool tables = false;

  List<Map<String, dynamic>> routes = [];

  AddClientController({
    ClientService? clientService,
    TaClientObservationService? taObservationService,
  }) : _clientService = clientService ?? ClientService(),
       _taObservationService =
           taObservationService ?? TaClientObservationService();

  Future<int> _getNextRouteOrder(int? route, int? frequency) async {
    final clients = route != null && frequency != null
        ? await ClientDao().getOrderedClientsByOperation(
            route: route,
            frequency: frequency,
          )
        : await ClientDao().getOrderedClients();
    if (clients.isEmpty) return 1;
    final last = clients.last['route_order'] ?? clients.last['id'];
    return (last ?? 0) + 1;
  }

  Future<void> loadRoutes() async {
    if (OperationContextService.hasContext) {
      manualRoute = false;
      selectedRoute = OperationContextService.activeRoute;
      frequency = OperationContextService.activeFrequency;
      routes = [
        {'route': OperationContextService.activeRoute, 'total': 0},
      ];
      notifyListeners();
      return;
    }

    final db = await DatabaseHelper.instance.database;
    final result = await db.rawQuery('''
      SELECT route, COUNT(*) as total
      FROM clients
      WHERE route > 0
      GROUP BY route
      ORDER BY route ASC
    ''');

    if (result.isEmpty) {
      manualRoute = true;
    } else {
      routes = result;
      selectedRoute = result.first['route'] as int;
    }

    notifyListeners();
  }

  void setManualRoute(bool value) {
    manualRoute = value;
    notifyListeners();
  }

  void setSelectedRoute(int? route) {
    selectedRoute = route;
    notifyListeners();
  }

  void setFrequency(int? value) {
    frequency = value;
    notifyListeners();
  }

  void setFridge(bool value) {
    fridge = value;
    notifyListeners();
  }

  void setDisplay(bool value) {
    display = value;
    notifyListeners();
  }

  void setCooler(bool value) {
    cooler = value;
    notifyListeners();
  }

  void setTables(bool value) {
    tables = value;
    notifyListeners();
  }

  Future<bool> saveClient({
    required LatLng position,
    required String businessName,
    required String clientName,
    required String lastNameP,
    required String lastNameM,
    required String street,
    required String street1,
    required String street2,
    required String postalCode,
    required String number,
    required String phone,
    required String colony,
    required String routeText,
    required String externalId,
    required String observations,
  }) async {
    if (saving) return false;

    saving = true;
    notifyListeners();

    try {
      final routeValue = manualRoute ? int.tryParse(routeText) : selectedRoute;
      final frequencyValue =
          frequency ?? OperationContextService.activeFrequency;
      final nextOrder = await _getNextRouteOrder(routeValue, frequencyValue);

      final normalizedExternalId = externalId.trim();
      await _clientService.insertClient({
        'business_name': businessName,
        'client_name': clientName,
        'last_name_p': lastNameP,
        'last_name_m': lastNameM,
        'street': street,
        'street1': street1,
        'street2': street2,
        'postal_code': postalCode,
        'number': number,
        'phone': phone,
        'colonia': colony,
        'route': routeValue,
        'frequency': frequencyValue,
        'has_fridge': fridge ? 1 : 0,
        'has_display': display ? 1 : 0,
        'has_cooler': cooler ? 1 : 0,
        'has_tables': tables ? 1 : 0,
        'route_order': nextOrder,
        'external_id': normalizedExternalId.isEmpty
            ? null
            : normalizedExternalId,
        'lat': position.latitude,
        'lng': position.longitude,
      });
      await _taObservationService.saveObservation(
        externalId: normalizedExternalId,
        externalBranchId: null,
        observation: observations,
      );

      return true;
    } catch (error) {
      debugPrint('AddClientController.saveClient error: $error');
      return false;
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  String? requiredField(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Campo obligatorio';
    }
    return null;
  }
}
