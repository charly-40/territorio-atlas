import 'package:flutter/material.dart';
import 'package:tracker_osm/dao/client_dao.dart';

import '../controllers/clients_ordered_controller.dart';
import '../controllers/clients_ordered_coordinator.dart';
import '../export/export_helper.dart';
import '../license/license_service.dart';
import '../services/operation_context_service.dart';

class ClientsOrderedScreen extends StatefulWidget {
  final LicenseService licenseService;

  const ClientsOrderedScreen({super.key, required this.licenseService});

  @override
  State<ClientsOrderedScreen> createState() => _ClientsOrderedScreenState();
}

class _ClientsOrderedScreenState extends State<ClientsOrderedScreen> {
  late final ClientsOrderedController _controller;
  late final ClientsOrderedCoordinator _coordinator;

  @override
  void initState() {
    super.initState();
    _controller = ClientsOrderedController();
    _coordinator = ClientsOrderedCoordinator();
    _controller.addListener(_onControllerChanged);
    _controller.loadClients();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _exportClients() async {
    final option = await _coordinator.pickExportOption(context);
    if (option == null) return;

    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;
    final clients = route != null && frequency != null
        ? await ClientDao().getClientsForGeneralExportByOperation(
            route: route,
            frequency: frequency,
          )
        : await ClientDao().getClientsForGeneralExport();

    if (option == 'xlsx') {
      final file = await ExportHelper.exportGeneralXLSX(clients);
      if (!mounted) return;
      await ExportHelper.shareFile(file);
      return;
    }

    if (option == 'csv') {
      final file = await ExportHelper.exportClientsCSV(clients);
      if (!mounted) return;
      await ExportHelper.openOrShare(context, file);
      return;
    }

    if (option == 'kml') {
      final file = await ExportHelper.exportClientsKML(clients);
      if (!mounted) return;
      await ExportHelper.openOrShare(context, file);
      return;
    }

    if (option == 'gpx') {
      final file = await ExportHelper.exportClientsGPX(clients);
      if (!mounted) return;
      await ExportHelper.openOrShare(context, file);
    }
  }

  Future<void> _deleteAllClients() async {
    final confirm = await _coordinator.confirmDeleteAll(context);
    if (!confirm) return;

    await _controller.deleteAllClients();
    if (!mounted) return;
    _showMsg('Todos los clientes fueron eliminados');
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    final success = await _controller.reorderClient(oldIndex, newIndex);
    if (!mounted) return;

    if (success) {
      _showMsg('Orden actualizado');
      return;
    }

    _showMsg(_controller.lastError ?? 'No se pudo actualizar el orden');
  }

  Future<void> _onDeleteClient(Map<String, dynamic> client) async {
    final confirm = await _coordinator.confirmDeleteClient(context);
    if (!confirm) return;

    final success = await _controller.deleteClient(client);
    if (!mounted) return;
    if (success) _showMsg('Cliente eliminado');
  }

  Future<void> _openClientActions(Map<String, dynamic> client) async {
    final option = await _coordinator.pickClientAction(context);
    if (!mounted || option == null) return;

    if (option == 'edit') {
      final changed = await _coordinator.openEditClient(context, client['id']);
      if (!mounted) return;
      if (changed == true) await _controller.loadClients();
      return;
    }

    if (option == 'show') {
      await _coordinator.openMapForClient(
        context,
        widget.licenseService,
        client,
        true,
      );
      if (!mounted) return;
      return;
    }

    if (option == 'mapedit') {
      await _coordinator.openMapForClient(
        context,
        widget.licenseService,
        client,
        false,
      );
      if (!mounted) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_controller.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final clientesVisibles = _controller.visibleClients;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clientes Ordenados'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: _exportClients,
          ),
          IconButton(
            icon: const Icon(Icons.delete_forever),
            onPressed: _deleteAllClients,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: DropdownButton<int?>(
              value: _controller.frequencyFilter,
              hint: const Text('Filtrar por frecuencia'),
              isExpanded: true,
              items: const [
                DropdownMenuItem(value: null, child: Text('Todas')),
                DropdownMenuItem(value: 1, child: Text('1 - Diario')),
                DropdownMenuItem(value: 2, child: Text('2 - L-M-V')),
                DropdownMenuItem(value: 3, child: Text('3 - M-J-S')),
                DropdownMenuItem(value: 4, child: Text('4 - L-J')),
                DropdownMenuItem(value: 5, child: Text('5 - M-V')),
                DropdownMenuItem(value: 6, child: Text('6 - M-S')),
              ],
              onChanged: (value) => _controller.setFrequencyFilter(value),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: DropdownButton<int?>(
              value: _controller.routeFilter,
              hint: const Text('Filtrar por ruta'),
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: null, child: Text('Todas')),
                ..._controller.routes.map(
                  (r) => DropdownMenuItem(value: r, child: Text('Ruta $r')),
                ),
              ],
              onChanged: (value) => _controller.setRouteFilter(value),
            ),
          ),
          const Divider(),

          Expanded(
            child: ReorderableListView.builder(
              itemCount: clientesVisibles.length,
              onReorder: _onReorder,
              itemBuilder: (context, index) {
                final client = clientesVisibles[index];
                final prevRoute = index > 0
                    ? clientesVisibles[index - 1]['route']
                    : null;
                final prevFrequency = index > 0
                    ? clientesVisibles[index - 1]['frequency']
                    : null;
                final currentRoute = client['route'];
                final currentFrequency = client['frequency'];
                final showHeader =
                    index == 0 ||
                    prevRoute != currentRoute ||
                    prevFrequency != currentFrequency;

                return Column(
                  key: ValueKey(client['id']),
                  children: [
                    if (showHeader)
                      Container(
                        padding: const EdgeInsets.all(8),
                        color: Colors.grey[200],
                        width: double.infinity,
                        child: Text(
                          'RUTA ${client['route']} - ${_controller.freqText(client['frequency'])}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _controller.freqColor(
                          client['frequency'],
                        ),
                        child: Text(
                          '${client['route_order']}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      title: Text(client['business_name'] ?? 'Sin nombre'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Cliente: ${client['client_name'] ?? ''}'),
                          Text('Ruta: ${client['route'] ?? ''}'),
                          Text(
                            'Frecuencia: ${_controller.freqText(client['frequency'])}',
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.drag_handle),
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () => _onDeleteClient(client),
                          ),
                        ],
                      ),
                      onTap: () => _openClientActions(client),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
