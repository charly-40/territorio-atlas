import 'package:flutter/material.dart';
import '../screens/edit_client_screen.dart';
import '../license/license_service.dart';
import '../screens/map_screen.dart';

class ClientsOrderedCoordinator {
  Future<bool> confirmDeleteClient(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text('Eliminar cliente'),
              content: const Text('¿Confirmas eliminación definitiva?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Eliminar'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<bool> confirmDeleteAll(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text('Borrar todos los clientes'),
              content: const Text(
                'Esto eliminará TODOS los clientes importados.\n\n¿Continuar?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Borrar'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<String?> pickClientAction(BuildContext context) async {
    return await showModalBottomSheet<String>(
      context: context,
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.map),
                title: const Text('Mostrar en mapa'),
                onTap: () => Navigator.pop(context, 'show'),
              ),
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Editar'),
                onTap: () => Navigator.pop(context, 'edit'),
              ),
              ListTile(
                leading: const Icon(Icons.open_with),
                title: const Text('Editar en mapa'),
                onTap: () => Navigator.pop(context, 'mapedit'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<String?> pickExportOption(BuildContext context) async {
    return await showModalBottomSheet<String>(
      context: context,
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.table_chart),
                title: const Text('Excel (XLSX)'),
                onTap: () => Navigator.pop(context, 'xlsx'),
              ),
              ListTile(
                leading: const Icon(Icons.text_snippet),
                title: const Text('CSV'),
                onTap: () => Navigator.pop(context, 'csv'),
              ),
              ListTile(
                leading: const Icon(Icons.public),
                title: const Text('Google Earth (KML)'),
                onTap: () => Navigator.pop(context, 'kml'),
              ),
              ListTile(
                leading: const Icon(Icons.gps_fixed),
                title: const Text('GPS Track (GPX)'),
                onTap: () => Navigator.pop(context, 'gpx'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<bool?> openEditClient(BuildContext context, int clientId) async {
    return await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditClientScreen(clientId: clientId)),
    );
  }

  Future<void> openMapForClient(
    BuildContext context,
    LicenseService licenseService,
    Map<String, dynamic> client,
    bool followMode,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          licenseService: licenseService,
          followMode: followMode,
          route: client['route'],
          frequency: client['frequency'],
          focusLat: client['lat'],
          focusLng: client['lng'],
          focusClientId: client['id'],
        ),
      ),
    );
  }
}
