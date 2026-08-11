import 'package:flutter/material.dart';

import '../dao/client_dao.dart';
import '../services/client_service.dart';
import '../services/erp_order_instruction_export_service.dart';
import '../services/operation_context_service.dart';
import 'edit_client_screen.dart';

class TerritorialOrganizationScreen extends StatefulWidget {
  const TerritorialOrganizationScreen({super.key});

  @override
  State<TerritorialOrganizationScreen> createState() =>
      _TerritorialOrganizationScreenState();
}

class _TerritorialOrganizationScreenState
    extends State<TerritorialOrganizationScreen> {
  bool loading = true;
  bool saving = false;
  bool exporting = false;
  bool hasChanges = false;
  List<Map<String, dynamic>> clients = [];

  int? get route => OperationContextService.activeRoute;
  int? get frequency => OperationContextService.activeFrequency;

  @override
  void initState() {
    super.initState();
    loadClients();
  }

  Future<void> loadClients() async {
    final activeRoute = route;
    final activeFrequency = frequency;

    if (activeRoute == null || activeFrequency == null) {
      setState(() {
        clients = [];
        loading = false;
      });
      return;
    }

    final data = await ClientDao().getOrderedClientsByOperation(
      route: activeRoute,
      frequency: activeFrequency,
    );

    if (!mounted) return;
    setState(() {
      clients = data.map((row) => Map<String, dynamic>.from(row)).toList();
      loading = false;
      hasChanges = false;
    });
  }

  void reorderClient(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;

    setState(() {
      final moved = clients.removeAt(oldIndex);
      clients.insert(newIndex, moved);
      hasChanges = true;
    });
  }

  Future<void> saveNewRouteOrder() async {
    final activeRoute = route;
    final activeFrequency = frequency;

    if (saving || activeRoute == null || activeFrequency == null) return;

    setState(() {
      saving = true;
    });

    try {
      final orderedIds = clients.map((client) => client['id'] as int).toList();

      await ClientService().updateManualRouteOrder(
        activeRoute,
        activeFrequency,
        orderedIds,
      );

      await loadClients();

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Nuevo recorrido guardado')),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('No se pudo guardar: $error')));
    } finally {
      if (mounted) {
        setState(() {
          saving = false;
        });
      }
    }
  }

  Future<void> generateErpOrderInstruction() async {
    final activeRoute = route;
    final activeFrequency = frequency;

    if (exporting ||
        clients.isEmpty ||
        activeRoute == null ||
        activeFrequency == null) {
      return;
    }

    final format = await showModalBottomSheet<ErpOrderInstructionFormat>(
      context: context,
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.picture_as_pdf),
                title: const Text('Compartir como PDF'),
                onTap: () =>
                    Navigator.pop(context, ErpOrderInstructionFormat.pdf),
              ),
              ListTile(
                leading: const Icon(Icons.description),
                title: const Text('Compartir como DOCX'),
                onTap: () =>
                    Navigator.pop(context, ErpOrderInstructionFormat.docx),
              ),
              ListTile(
                leading: const Icon(Icons.table_chart),
                title: const Text('Compartir como XLSX'),
                onTap: () =>
                    Navigator.pop(context, ErpOrderInstructionFormat.xlsx),
              ),
            ],
          ),
        );
      },
    );

    if (format == null) return;

    setState(() {
      exporting = true;
    });

    try {
      await ErpOrderInstructionExportService().generateAndShare(
        clients: clients,
        format: format,
        route: activeRoute,
        frequency: activeFrequency,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('Instructivo ${format.label} generado')),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('No se pudo generar el instructivo: $error')),
        );
    } finally {
      if (mounted) {
        setState(() {
          exporting = false;
        });
      }
    }
  }

  String clientIdentifier(Map<String, dynamic> client) {
    final externalId = client['external_id']?.toString().trim() ?? '';
    if (externalId.isNotEmpty) return externalId;
    return client['id']?.toString() ?? '-';
  }

  int? _asInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  Future<void> openClientEditor(Map<String, dynamic> client) async {
    final clientId = _asInt(client['id']);
    if (clientId == null) return;

    final oldRoute = _asInt(client['route']);
    final oldFrequency = _asInt(client['frequency']);
    final oldOrder = _asInt(client['route_order']);

    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditClientScreen(clientId: clientId)),
    );

    if (!mounted || updated != true) return;

    final updatedClient = await ClientDao().getClientById(clientId);
    if (!mounted) return;

    if (updatedClient == null) {
      setState(() {
        clients.removeWhere((item) => _asInt(item['id']) == clientId);
      });
      return;
    }

    final activeRoute = route;
    final activeFrequency = frequency;
    final newRoute = _asInt(updatedClient['route']);
    final newFrequency = _asInt(updatedClient['frequency']);
    final newOrder = _asInt(updatedClient['route_order']);

    if (newRoute != activeRoute ||
        newFrequency != activeFrequency ||
        newOrder != oldOrder ||
        oldRoute != newRoute ||
        oldFrequency != newFrequency) {
      await loadClients();
      return;
    }

    setState(() {
      final index = clients.indexWhere(
        (item) => _asInt(item['id']) == clientId,
      );
      if (index >= 0) {
        clients[index] = Map<String, dynamic>.from(updatedClient);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeRoute = route;
    final activeFrequency = frequency;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Organización Territorial'),
            Text(
              'Ruta ${activeRoute ?? '-'} · Frecuencia ${activeFrequency ?? '-'}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: exporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.description),
                  label: const Text('Generar instructivo ERP'),
                  onPressed:
                      clients.isNotEmpty &&
                          !exporting &&
                          activeRoute != null &&
                          activeFrequency != null
                      ? generateErpOrderInstruction
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: const Text('Guardar nuevo recorrido'),
                  onPressed: hasChanges && !saving ? saveNewRouteOrder : null,
                ),
              ),
            ],
          ),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : activeRoute == null || activeFrequency == null
          ? const Center(
              child: Text('Selecciona una operación para organizar.'),
            )
          : clients.isEmpty
          ? const Center(child: Text('No hay clientes en esta operación.'))
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 88),
              itemCount: clients.length,
              onReorder: reorderClient,
              itemBuilder: (context, index) {
                final client = clients[index];
                final currentOrder = client['route_order'] ?? '-';
                final businessName =
                    client['business_name']?.toString() ?? 'Sin nombre';
                final id = clientIdentifier(client);

                return GestureDetector(
                  key: ValueKey(client['id']),
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: () => openClientEditor(client),
                  child: ListTile(
                    leading: CircleAvatar(child: Text(currentOrder.toString())),
                    title: Text(id.toString()),
                    subtitle: Text(businessName),
                    trailing: const Icon(Icons.drag_handle),
                  ),
                );
              },
            ),
    );
  }
}
