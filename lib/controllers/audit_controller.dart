import 'package:flutter/material.dart';
import '../dao/client_dao.dart';
import '../services/operation_context_service.dart';

class AuditController extends ChangeNotifier {
  bool loading = true;
  List<Map<String, dynamic>> clients = [];

  Future<void> loadClients() async {
    loading = true;
    notifyListeners();

    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;
    final data = route != null && frequency != null
        ? await ClientDao().getAuditClientsByOperation(
            route: route,
            frequency: frequency,
          )
        : await ClientDao().getAuditClients();
    clients = data.where((c) {
      return c['missing_id'] == 1 ||
          c['missing_frequency'] == 1 ||
          c['missing_order'] == 1;
    }).toList();

    loading = false;
    notifyListeners();
  }

  String issues(Map<String, dynamic> client) {
    final list = <String>[];

    if (client['missing_id'] == 1) list.add('Sin ID');
    if (client['missing_frequency'] == 1) list.add('Sin frecuencia');
    if (client['missing_order'] == 1) list.add('Sin orden');

    return list.join(' • ');
  }

  Color issueColor(Map<String, dynamic> client) {
    if (client['missing_id'] == 1 || client['missing_frequency'] == 1) {
      return Colors.red;
    }
    return Colors.orange;
  }
}
