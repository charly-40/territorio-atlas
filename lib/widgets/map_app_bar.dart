import 'package:flutter/material.dart';

import '../screens/history_screen.dart';
import '../screens/audit_screen.dart';
import '../screens/clients_ordered_screen.dart';

import '../license/license_service.dart';

class MapAppBar extends StatelessWidget implements PreferredSizeWidget {
  final LicenseService licenseService;
  final bool followMode;
  final bool isTracking;
  final bool isPaused;
  final List<int> selectedGuideSessions;
  final bool hasRoutes;
  final bool hasGuideSessions;
  final VoidCallback? onRouteSelectionRequested;
  final VoidCallback? onGuideSessionsSelectionRequested;
  final VoidCallback? onSwitchModeRequested;

  const MapAppBar({
    super.key,
    required this.licenseService,
    required this.followMode,
    required this.isTracking,
    required this.isPaused,
    required this.selectedGuideSessions,
    required this.hasRoutes,
    required this.hasGuideSessions,
    this.onRouteSelectionRequested,
    this.onGuideSessionsSelectionRequested,
    this.onSwitchModeRequested,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  // ================= INDICADOR LICENCIA =================

  Future<String> _licenseIndicator() async {
    final token = await licenseService.getToken();

    if (token == null) {
      return "🔴 Sin licencia";
    }

    final serverDeviceId = await licenseService.cache.getServerDeviceId();
    if (serverDeviceId == null || serverDeviceId.isEmpty) {
      final trial = await licenseService.getTrialCount();
      return "🟡 Trial $trial/${LicenseService.maxTrialSessions}";
    }

    final deviceId = await licenseService.getDeviceId();
    if (serverDeviceId == deviceId) {
      return "🟢 Licencia activa";
    }

    return "🔴 Dispositivo no autorizado";
  }

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.swap_horiz),
        tooltip: 'Alternar modo edición/seguimiento',
        onPressed: onSwitchModeRequested,
      ),
      title: FutureBuilder<String>(
        future: _licenseIndicator(),
        builder: (context, snapshot) {
          final licenseText = snapshot.data ?? "Verificando licencia...";

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Territorio Atlas (by Charly)'),

              Text(
                followMode
                    ? '🟣 Seguimiento'
                    : isTracking
                    ? (isPaused ? '⏸ Pausado' : '● Grabando')
                    : '■ Detenido',
                style: TextStyle(
                  fontSize: 13,
                  color: followMode
                      ? Colors.purple
                      : isTracking
                      ? (isPaused ? Colors.orange : Colors.green)
                      : Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),

              Text(
                licenseText,
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ],
          );
        },
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.list),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HistoryScreen()),
            );
          },
        ),

        IconButton(
          icon: const Icon(Icons.fact_check),
          tooltip: 'Validación',
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AuditScreen()),
            );
          },
        ),

        IconButton(
          icon: const Icon(Icons.format_list_numbered),
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ClientsOrderedScreen(
                  licenseService: licenseService,
                ),
              ),
            );
          },
        ),

        // ================= SELECTOR DE RUTA =================
        IconButton(
          icon: const Icon(Icons.alt_route),
          tooltip: 'Seleccionar ruta',
          onPressed:
              hasRoutes ? onRouteSelectionRequested : null,
        ),

        // ================= RECORRIDOS GUÍA =================
        IconButton(
          icon: const Icon(Icons.route),
          tooltip: 'Cargar recorridos guía',
          onPressed:
              hasGuideSessions ? onGuideSessionsSelectionRequested : null,
        ),
      ],
    );
  }
}
