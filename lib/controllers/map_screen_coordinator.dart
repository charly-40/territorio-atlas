import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../screens/add_client_screen.dart';
import '../screens/edit_client_screen.dart';

class MapScreenCoordinator {
  Future<String?> requestSessionName(BuildContext context) async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text('Nombre de la ruta'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'Ej: Ruta Norte Lunes',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, controller.text.trim());
              },
              child: const Text('Iniciar'),
            ),
          ],
        );
      },
    );

    return name?.trim();
  }

  Future<bool> confirmBrokenOrder(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) {
            return AlertDialog(
              title: const Text('Orden no seguido'),
              content: const Text(
                'No seguiste el orden de la ruta.\n\n¿Deseas actualizarlo?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('No'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Sí'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<bool> confirmIncompleteRoute(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) {
            return AlertDialog(
              title: const Text('Ruta incompleta'),
              content: const Text(
                'Faltan clientes por registrar.\n\n'
                'Puedes cerrar la sesion y conservar la evidencia.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Continuar ruta'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Cerrar sesion'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<bool> confirmMoveClient(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) {
            return AlertDialog(
              title: const Text('Mover cliente'),
              content: const Text('¿Mover cliente a esta ubicación?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Mover'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<String?> chooseClientAction(BuildContext context) async {
    return await showModalBottomSheet<String>(
      context: context,
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Editar cliente'),
                onTap: () {
                  Navigator.pop(context, 'edit');
                },
              ),
              ListTile(
                leading: const Icon(Icons.open_with),
                title: const Text('Mover ubicación'),
                onTap: () {
                  Navigator.pop(context, 'move');
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<int?> chooseRouteSelection(
    BuildContext context,
    List<int> availableRoutes,
    Map<int, int> routeCounts,
  ) async {
    return await showDialog<int>(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text('Seleccionar ruta'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: availableRoutes.map((r) {
                final count = routeCounts[r] ?? 0;
                return ListTile(
                  title: Text('Ruta $r'),
                  subtitle: Text('$count clientes'),
                  onTap: () {
                    Navigator.pop(context, r);
                  },
                );
              }).toList(),
            ),
          ),
        );
      },
    );
  }

  Future<List<int>?> chooseGuideSessions(
    BuildContext context,
    List<Map<String, dynamic>> sessions,
    List<int> selectedGuideSessions,
  ) async {
    final selected = <int>{...selectedGuideSessions};

    return await showDialog<List<int>>(
      context: context,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text('Seleccionar recorridos'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: sessions.map((session) {
                    final id = session['id'] as int;
                    final name = session['name'] ?? 'Sin nombre';

                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      onChanged: (value) {
                        setStateDialog(() {
                          if (value == true) {
                            selected.add(id);
                          } else {
                            selected.remove(id);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context, selected.toList());
                  },
                  child: const Text('Cargar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<bool?> navigateToAddClient(
    BuildContext context,
    LatLng point,
  ) async {
    return await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddClientScreen(position: point),
      ),
    );
  }

  Future<bool?> navigateToEditClient(
    BuildContext context,
    int clientId,
  ) async {
    return await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditClientScreen(clientId: clientId),
      ),
    );
  }
}
