import 'package:flutter/material.dart';
import '../widgets/license_banner.dart';
import '../license/license_service.dart';
import '../controllers/dashboard_controller.dart';
import 'imports_screen.dart';
import '../screens/commercial_access_screen.dart';
import '../services/operation_context_service.dart';
import 'select_operation_screen.dart';
import 'offline_maps_screen.dart';

class DashboardScreen extends StatefulWidget {
  final LicenseService licenseService;

  const DashboardScreen({super.key, required this.licenseService});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DashboardController _controller;

  static const Color _pageBackground = Color(0xFFF5F7F1);
  static const Color _panelBackground = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF17231B);
  static const Color _muted = Color(0xFF566355);
  static const Color _green = Color(0xFF2D6A4F);
  static const Color _greenSoft = Color(0xFFE8F2EA);
  static const Color _orange = Color(0xFFCA7A2A);
  static const Color _orangeSoft = Color(0xFFF9ECE0);
  static const Color _border = Color(0xFFD9E0D3);

  @override
  void initState() {
    super.initState();
    _controller = DashboardController(licenseService: widget.licenseService);
    _controller.loadStats();
  }

  String _currentDateLabel() {
    final now = DateTime.now().toLocal();
    return '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
  }

  Widget _buildStatusPill({
    required String label,
    required String value,
    required IconData icon,
    required Color background,
    required Color foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foreground.withValues(alpha: 0.15)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 8),
          Text(
            '$label $value',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
    required Color accent,
    required Color tint,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        width: 176,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _panelBackground,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: accent, size: 20),
            ),
            const SizedBox(height: 12),
            Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: _muted, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricBlock({
    required String title,
    required String value,
    required Color accent,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _panelBackground,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final created = _controller.stats['created'] ?? 0;
        final moved = _controller.stats['moved'] ?? 0;
        final edited = _controller.stats['edited'] ?? 0;
        final deleted = _controller.stats['deleted'] ?? 0;
        final totalToday = created + moved + edited + deleted;
        final progress = totalToday == 0
            ? 0.0
            : (totalToday / 12.0).clamp(0.0, 1.0);
        final currentDateLabel = _currentDateLabel();

        final routeLabel = OperationContextService.activeRoute == null
            ? 'Sin ruta'
            : 'Ruta ${OperationContextService.activeRoute}';
        final frequencyLabel = OperationContextService.activeFrequency == null
            ? 'Sin frecuencia'
            : 'Frecuencia ${OperationContextService.activeFrequency}';
        final trackingLabel = OperationContextService.hasContext
            ? 'Seguimiento activo'
            : 'Seguimiento inactivo';
        final gpsLabel = OperationContextService.hasContext
            ? 'GPS listo'
            : 'GPS pendiente';
        final syncLabel = 'ERP listo';

        return Scaffold(
          backgroundColor: _pageBackground,
          appBar: AppBar(
            title: const Text(
              'TERRITORIO ATLAS \n Centro de control territorial',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Cambiar operación',
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SelectOperationScreen(
                        licenseService: widget.licenseService,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.swap_horiz, color: _ink),
              ),
            ],
            backgroundColor: Colors.transparent,
            foregroundColor: _ink,
            elevation: 0,
            centerTitle: false,
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LicenseBanner(service: widget.licenseService),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _panelBackground,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: _border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'Operación activa',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: _green,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Control territorial operativo',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      color: _ink,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _greenSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'H24',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: _green,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Fecha $currentDateLabel · $routeLabel · $frequencyLabel',
                            style: const TextStyle(
                              fontSize: 13,
                              color: _muted,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildStatusPill(
                                label: 'Seguimiento:',
                                value: trackingLabel,
                                icon: Icons.track_changes,
                                background: _greenSoft,
                                foreground: _green,
                              ),
                              _buildStatusPill(
                                label: 'GPS:',
                                value: gpsLabel,
                                icon: Icons.gps_fixed,
                                background: _orangeSoft,
                                foreground: _orange,
                              ),
                              _buildStatusPill(
                                label: 'ERP:',
                                value: syncLabel,
                                icon: Icons.sync_alt,
                                background: _greenSoft,
                                foreground: _green,
                              ),
                              _buildStatusPill(
                                label: 'Licencia:',
                                value: 'operativa',
                                icon: Icons.verified_user_outlined,
                                background: _orangeSoft,
                                foreground: _orange,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              _buildMetricBlock(
                                title: 'Visitas del día',
                                value: '$created',
                                accent: _green,
                              ),
                              const SizedBox(width: 12),
                              _buildMetricBlock(
                                title: 'Cambios del día',
                                value: '$totalToday',
                                accent: _orange,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Progreso del día',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _green,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 8,
                              backgroundColor: _greenSoft,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                _green,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Operación Territorial',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _buildActionCard(
                          icon: Icons.navigation_outlined,
                          label: 'Seguimiento',
                          subtitle: 'Operación diaria, visitas y GPS vivo',
                          onTap: () => _controller.openFollowOperation(context),
                          accent: _green,
                          tint: _greenSoft,
                        ),
                        _buildActionCard(
                          icon: Icons.edit_location_alt_outlined,
                          label: 'Edición Territorial',
                          subtitle: 'Alta, corrección y recorridos guía',
                          onTap: () => _controller.openTerritorialEdit(context),
                          accent: _orange,
                          tint: _orangeSoft,
                        ),
                        _buildActionCard(
                          icon: Icons.format_list_numbered_outlined,
                          label: 'Organización Territorial',
                          subtitle: 'Orden manual de la operación activa',
                          onTap: () =>
                              _controller.openTerritorialOrganization(context),
                          accent: _green,
                          tint: _greenSoft,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'ERP / Sincronización',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _buildActionCard(
                          icon: Icons.sync_alt_outlined,
                          label: 'Sincronización ERP',
                          subtitle: 'Revisa y envía cambios operativos',
                          onTap: () => _controller.openErpSync(context),
                          accent: _green,
                          tint: _greenSoft,
                        ),
                        _buildActionCard(
                          icon: Icons.cloud_upload_outlined,
                          label: 'Importaciones',
                          subtitle: 'ERP, histórico y actualización mensual',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ImportsScreen(
                                  controller: _controller,
                                  licenseService: widget.licenseService,
                                ),
                              ),
                            );
                          },
                          accent: _orange,
                          tint: _orangeSoft,
                        ),
                        _buildActionCard(
                          icon: Icons.fact_check_outlined,
                          label: 'Validación',
                          subtitle: 'Comprueba datos y novedades del día',
                          onTap: () => _controller.openAudit(context),
                          accent: _green,
                          tint: _greenSoft,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Infraestructura',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _buildActionCard(
                          icon: Icons.download_for_offline_outlined,
                          label: 'Mapas Offline',
                          subtitle: 'Infraestructura territorial sin conexión',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const OfflineMapsScreen(),
                              ),
                            );
                          },
                          accent: _green,
                          tint: _greenSoft,
                        ),
                        _buildActionCard(
                          icon: Icons.inventory_2_outlined,
                          label: 'Catálogo Maestro',
                          subtitle: 'Productos, precios y promociones vigentes',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const CommercialAccessScreen(),
                              ),
                            );
                          },
                          accent: _orange,
                          tint: _orangeSoft,
                        ),
                        _buildActionCard(
                          icon: Icons.history_outlined,
                          label: 'Recorridos',
                          subtitle:
                              'Revisa recorridos actuales y sesión activa',
                          onTap: () => _controller.openHistory(context),
                          accent: _green,
                          tint: _greenSoft,
                        ),
                        _buildActionCard(
                          icon: Icons.settings_backup_restore_outlined,
                          label: 'Respaldos y Recuperación',
                          subtitle: 'Mantenimiento y continuidad operativa',
                          onTap: () => _controller.openBackupRecovery(context),
                          accent: _orange,
                          tint: _orangeSoft,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'este programa no sustituye al sistema principal, solo es una herramienta complementaria.',
                      style: TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
