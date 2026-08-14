import 'package:flutter/material.dart';
import '../screens/map_screen.dart';
import '../screens/clients_ordered_screen.dart';
import '../screens/audit_screen.dart';
import '../screens/history_screen.dart';
import '../screens/phone_directory_screen.dart';
import '../screens/backup_recovery_screen.dart';
import '../screens/bitacora_screen.dart';
import '../screens/erp_sync_screen.dart';
import '../screens/follow_operation_screen.dart';
import '../import/erp_selector_screen.dart';
import '../screens/territorial_edit_screen.dart';
import '../screens/territorial_organization_screen.dart';
import '../license/license_service.dart';
import '../dao/session_dao.dart';
import '../services/operation_context_service.dart';

class DashboardCoordinator {
  Future<void> openMap(
    BuildContext context,
    LicenseService licenseService,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          licenseService: licenseService,
          route: OperationContextService.activeRoute,
          frequency: OperationContextService.activeFrequency,
        ),
      ),
    );
  }

  Future<void> openFollow(
    BuildContext context,
    LicenseService licenseService,
  ) async {
    final freq =
        OperationContextService.activeFrequency ??
        await _selectFrequency(context);
    if (!context.mounted || freq == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MapScreen(
          licenseService: licenseService,
          followMode: true,
          frequency: freq,
          route: OperationContextService.activeRoute,
        ),
      ),
    );
  }

  Future<void> openClients(
    BuildContext context,
    LicenseService licenseService,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ClientsOrderedScreen(licenseService: licenseService),
      ),
    );
  }

  Future<void> openAudit(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AuditScreen()),
    );
  }

  Future<void> openHistory(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HistoryScreen()),
    );
  }

  Future<void> openBackupRecovery(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BackupRecoveryScreen()),
    );
  }

  Future<void> openPhoneDirectory(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PhoneDirectoryScreen()),
    );
  }

  Future<void> openBitacora(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BitacoraScreen()),
    );
  }

  Future<void> openErpSync(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ErpSyncScreen()),
    );
  }

  Future<void> importERP(BuildContext context) async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ErpSelectorScreen()),
    );
  }

  Future<void> openFollowOperation(
    BuildContext context,
    LicenseService licenseService,
  ) async {
    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;
    List<int> guideSessionIds = [];

    if (route != null && frequency != null) {
      guideSessionIds = await _selectOptionalGuideSessions(
        context,
        route,
        frequency,
      );
      if (!context.mounted) return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FollowOperationScreen(
          licenseService: licenseService,
          route: route,
          frequency: frequency,
          guideSessionIds: guideSessionIds,
        ),
      ),
    );
  }

  Future<void> openTerritorialEdit(
    BuildContext context,
    LicenseService licenseService,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TerritorialEditScreen(licenseService: licenseService),
      ),
    );
  }

  Future<void> openTerritorialOrganization(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TerritorialOrganizationScreen()),
    );
  }

  Future<int?> _selectFrequency(BuildContext context) async {
    return await showDialog<int>(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text('Seleccionar Frecuencia'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(6, (i) {
              final f = i + 1;
              return ListTile(
                title: Text('Frecuencia $f'),
                onTap: () => Navigator.pop(context, f),
              );
            }),
          ),
        );
      },
    );
  }

  Future<List<int>> _selectOptionalGuideSessions(
    BuildContext context,
    int route,
    int frequency,
  ) async {
    final sessions = await SessionDao().getGuideSessions(
      route: route,
      frequency: frequency,
    );

    if (!context.mounted || sessions.isEmpty) return [];

    final loadGuides =
        await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Recorrido guia'),
            content: const Text(
              'Deseas cargar un recorrido guia para esta operacion?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Elegir'),
              ),
            ],
          ),
        ) ??
        false;

    if (!context.mounted || !loadGuides) return [];

    final selected = <int>{};
    final result = await showDialog<List<int>>(
      context: context,
      builder: (_) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: Text('Ruta $route - Frecuencia $frequency'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: sessions.map((session) {
                    final id = session['id'] as int;
                    final name = session['name'] ?? 'Sin nombre';

                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name.toString()),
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
                  onPressed: () => Navigator.pop(context, selected.toList()),
                  child: const Text('Cargar'),
                ),
              ],
            );
          },
        );
      },
    );

    return result ?? [];
  }
}
