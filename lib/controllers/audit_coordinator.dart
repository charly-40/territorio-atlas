import 'package:flutter/material.dart';
import '../screens/edit_client_screen.dart';

class AuditCoordinator {
  Future<bool?> openEditClient(BuildContext context, int clientId) async {
    return await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditClientScreen(clientId: clientId),
      ),
    );
  }
}
