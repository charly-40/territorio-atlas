import 'package:flutter/material.dart';
import '../dao/client_dao.dart';
import '../services/client_service.dart';
import '../services/ta_client_observation_service.dart';

class EditClientController extends ChangeNotifier {
  final TaClientObservationService _taObservationService;

  EditClientController({TaClientObservationService? taObservationService})
    : _taObservationService =
          taObservationService ?? TaClientObservationService();

  bool loading = true;
  int? frequency;
  int routeOrder = 0;
  bool fridge = false;
  bool display = false;
  bool cooler = false;
  bool tables = false;
  String? externalBranchId;

  Future<Map<String, dynamic>?> loadClient(int clientId) async {
    final data = await ClientDao().getClientById(clientId);
    if (data == null) {
      loading = false;
      notifyListeners();
      return null;
    }

    frequency = data['frequency'];
    routeOrder = data['route_order'] ?? 0;
    fridge = data['has_fridge'] == 1;
    display = data['has_display'] == 1;
    cooler = data['has_cooler'] == 1;
    tables = data['has_tables'] == 1;
    externalBranchId = data['external_branch_id']?.toString();

    loading = false;
    notifyListeners();
    return data;
  }

  Future<bool> saveClient({
    required int clientId,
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
    required String externalId,
    required String observations,
  }) async {
    try {
      await ClientService().updateClient(clientId, {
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
        'frequency': frequency,
        'has_fridge': fridge ? 1 : 0,
        'has_display': display ? 1 : 0,
        'has_cooler': cooler ? 1 : 0,
        'has_tables': tables ? 1 : 0,
        'route_order': routeOrder,
        'external_id': externalId.trim().isEmpty ? null : externalId.trim(),
      });
      await _taObservationService.saveObservation(
        externalId: externalId,
        externalBranchId: externalBranchId,
        observation: observations,
      );
      return true;
    } catch (error) {
      debugPrint('EditClientController.saveClient error: $error');
      return false;
    }
  }

  Future<bool> deleteClient(int clientId) async {
    try {
      await ClientService().deleteClient(clientId);
      return true;
    } catch (error) {
      debugPrint('EditClientController.deleteClient error: $error');
      return false;
    }
  }

  void setFrequency(int? value) {
    frequency = value;
    notifyListeners();
  }

  void setRouteOrder(int value) {
    routeOrder = value;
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
}
