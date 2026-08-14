import 'package:flutter/material.dart';
import '../license/license_service.dart';
import '../db/change_log_repository.dart';
import 'dashboard_coordinator.dart';
import '../services/sales_import_service.dart';
import '../services/route_import_service.dart';

class DashboardController extends ChangeNotifier {
  final ChangeLogRepository _repo;
  final DashboardCoordinator _coordinator;
  final salesImportService = SalesImportService();
  final routeImportService = RouteImportService();
  final LicenseService licenseService;

  Map<String, int> stats = {
    'created': 0,
    'moved': 0,
    'edited': 0,
    'deleted': 0,
  };

  DashboardController({
    required this.licenseService,
    ChangeLogRepository? repo,
    DashboardCoordinator? coordinator,
  }) : _repo = repo ?? ChangeLogRepository(),
       _coordinator = coordinator ?? DashboardCoordinator();

  Future<void> loadStats() async {
    final today = DateTime.now().toIso8601String().substring(0, 10);

    try {
      final data = await _repo.getTodayStats(today);
      stats = data;
      notifyListeners();
    } catch (error) {
      debugPrint('Error cargando estadísticas: $error');
    }
  }

  Future<void> openFollowOperation(BuildContext context) async {
    await _coordinator.openFollowOperation(context, licenseService);
    await loadStats();
  }

  Future<void> openTerritorialEdit(BuildContext context) async {
    await _coordinator.openTerritorialEdit(context, licenseService);
    await loadStats();
  }

  Future<void> openTerritorialOrganization(BuildContext context) async {
    await _coordinator.openTerritorialOrganization(context);
    await loadStats();
  }

  Future<void> openClients(BuildContext context) async {
    await _coordinator.openClients(context, licenseService);
    await loadStats();
  }

  Future<void> openAudit(BuildContext context) async {
    await _coordinator.openAudit(context);
    await loadStats();
  }

  Future<void> openHistory(BuildContext context) async {
    await _coordinator.openHistory(context);
    await loadStats();
  }

  Future<void> openBackupRecovery(BuildContext context) async {
    await _coordinator.openBackupRecovery(context);
    await loadStats();
  }

  Future<void> openPhoneDirectory(BuildContext context) async {
    await _coordinator.openPhoneDirectory(context);
    await loadStats();
  }

  Future<void> openBitacora(BuildContext context) async {
    await _coordinator.openBitacora(context);
    await loadStats();
  }

  Future<void> openErpSync(BuildContext context) async {
    await _coordinator.openErpSync(context);
    await loadStats();
  }

  Future<void> importERP(BuildContext context) async {
    await _coordinator.importERP(context);
    await loadStats();
  }

  Future<void> importSalesHistory(BuildContext context) async {
    final result = await salesImportService.importSalesCsv();

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Importación ventas'),
        content: Text(result),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> importMonthlySales(BuildContext context) async {
    final result = await salesImportService.importMonthlySalesCsv();

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Importación mensual'),
        content: Text(result),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> importDailySales(BuildContext context) async {
    final result = await salesImportService.importDailySales();

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,

      builder: (_) => AlertDialog(
        title: const Text('Importación diaria'),

        content: Text(result),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),

            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> importRoutes(BuildContext context) async {
    await _importRoute(context, 'Importar recorridos');
  }

  Future<void> _importRoute(BuildContext context, String title) async {
    String result;

    try {
      result = await routeImportService.importRoute();
    } catch (error) {
      result = 'Error importando recorrido: $error';
    }

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(result),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }
}
