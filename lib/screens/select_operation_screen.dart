import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../controllers/dashboard_controller.dart';
import '../db/database_helper.dart';
import '../license/license_service.dart';
import '../services/operation_context_service.dart';
import 'backup_recovery_screen.dart';
import 'dashboard_screen.dart';
import 'imports_screen.dart';

class OperationSummary {
  final int totalClients;
  final Map<int, int> clientsByRoute;

  const OperationSummary({
    required this.totalClients,
    required this.clientsByRoute,
  });
}

class LicenseSnapshot {
  final LicenseStatus status;
  final DateTime? expiration;
  final String? token;
  final bool hasToken;
  final bool hasServerDeviceId;
  final int trialSessions;

  const LicenseSnapshot({
    required this.status,
    required this.expiration,
    required this.token,
    required this.hasToken,
    required this.hasServerDeviceId,
    required this.trialSessions,
  });

  bool get hasValidExpiration {
    if (expiration == null) return true;
    return !expiration!.isBefore(DateTime.now());
  }

  bool get isTrial => hasToken && !hasServerDeviceId && hasValidExpiration;

  int get remainingTrialSessions {
    final remaining = LicenseService.maxTrialSessions - trialSessions;
    return remaining < 0 ? 0 : remaining;
  }

  String get displayToken {
    final value = token?.trim() ?? '';
    if (value.isEmpty) return 'Sin token';
    return value;
  }
}

List<int> extractDistinctRoutes(List<Map<String, dynamic>> rows) {
  final routes = rows
      .map((row) => row['route'])
      .whereType<int>()
      .where((route) => route > 0)
      .toSet()
      .toList();

  routes.sort();
  return routes;
}

List<int> extractDistinctFrequencies(List<Map<String, dynamic>> rows) {
  final frequencies = rows
      .map((row) => row['frequency'])
      .whereType<int>()
      .where((frequency) => frequency > 0)
      .toSet()
      .toList();

  frequencies.sort();
  return frequencies;
}

List<int> extractDistinctFrequenciesForRoute(
  List<Map<String, dynamic>> rows,
  int route,
) {
  return extractDistinctFrequencies(
    rows.where((row) => row['route'] == route).toList(),
  );
}

class SelectOperationScreen extends StatefulWidget {
  final LicenseService licenseService;

  const SelectOperationScreen({super.key, required this.licenseService});

  @override
  State<SelectOperationScreen> createState() => _SelectOperationScreenState();
}

class _SelectOperationScreenState extends State<SelectOperationScreen> {
  static const Color _background = Color(0xFFF7FAFF);
  static const Color _atlasBlue = Color(0xFF052554);
  static const Color _accentBlue = Color(0xFF145CFF);
  static const Color _accentGreen = Color(0xFF118847);
  static const Color _ink = Color(0xFF07142C);
  static const Color _muted = Color(0xFF52617A);
  static const Color _border = Color(0xFFE0E6F0);

  bool loading = true;
  List<Map<String, dynamic>> operations = [];
  OperationSummary summary = const OperationSummary(
    totalClients: 0,
    clientsByRoute: {},
  );
  LicenseSnapshot? licenseSnapshot;
  String _atlasVersion = '';

  @override
  void initState() {
    super.initState();
    loadOperations();
  }

  Future<void> loadOperations() async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery('''
      SELECT DISTINCT route, frequency
      FROM clients
      ORDER BY route, frequency
    ''');

    final totalClientsResult = await db.rawQuery('''
      SELECT COUNT(*) AS total
      FROM clients
    ''');

    final clientsByRouteResult = await db.rawQuery('''
      SELECT route, COUNT(*) AS total
      FROM clients
      WHERE route > 0
      GROUP BY route
    ''');

    final token = await widget.licenseService.getToken();
    final licenseStatus = await widget.licenseService.getStatus();
    final expiration = await widget.licenseService.getExpirationDate();
    final serverDeviceId = await widget.licenseService.getServerDeviceId();
    final trialSessions = await widget.licenseService.getTrialCount();
    final packageInfo = await PackageInfo.fromPlatform();

    if (!mounted) return;

    setState(() {
      operations = result;
      summary = OperationSummary(
        totalClients: (totalClientsResult.first['total'] as int?) ?? 0,
        clientsByRoute: {
          for (final row in clientsByRouteResult)
            if (row['route'] is int)
              row['route'] as int: (row['total'] as int?) ?? 0,
        },
      );
      licenseSnapshot = LicenseSnapshot(
        status: licenseStatus,
        expiration: expiration,
        token: token,
        hasToken: token != null && token.isNotEmpty,
        hasServerDeviceId: serverDeviceId != null && serverDeviceId.isNotEmpty,
        trialSessions: trialSessions,
      );
      _atlasVersion = '${packageInfo.version}+${packageInfo.buildNumber}';
      loading = false;
    });
  }

  void selectOperation(int route, int frequency) {
    OperationContextService.setContext(route: route, frequency: frequency);

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => DashboardScreen(licenseService: widget.licenseService),
      ),
    );
  }

  Future<void> chooseFrequencyForRoute(int route) async {
    final frequencies = extractDistinctFrequenciesForRoute(operations, route);
    if (frequencies.isEmpty) return;

    final frequency = await showDialog<int>(
      context: context,
      builder: (_) {
        return AlertDialog(
          backgroundColor: const Color(0xFFFAFBFD),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text('Ruta $route'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: frequencies.map((frequency) {
              return ListTile(
                title: Text(getFrequencyLabel(frequency)),
                onTap: () => Navigator.pop(context, frequency),
              );
            }).toList(),
          ),
        );
      },
    );

    if (!mounted || frequency == null) return;
    selectOperation(route, frequency);
  }

  void openImports() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImportsScreen(
          controller: DashboardController(
            licenseService: widget.licenseService,
          ),
          licenseService: widget.licenseService,
        ),
      ),
    );
  }

  void openRestore() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BackupRecoveryScreen()),
    );
  }

  String getFrequencyLabel(int frequency) {
    switch (frequency) {
      case 1:
        return 'Frecuencia 1 - Visitas diarias';
      case 2:
        return 'Frecuencia 2 - Lunes, Miercoles y Viernes';
      case 3:
        return 'Frecuencia 3 - Martes, Jueves y Sabado';
      case 4:
        return 'Frecuencia 4 - Lunes y Jueves';
      case 5:
        return 'Frecuencia 5 - Martes y Viernes';
      case 6:
        return 'Frecuencia 6 - Miercoles y Sabado';
      default:
        return 'Frecuencia desconocida';
    }
  }

  String _formatLicenseStatus(LicenseSnapshot? snapshot) {
    if (snapshot == null) return 'Verificando';
    if (snapshot.isTrial) return 'Prueba';
    switch (snapshot.status) {
      case LicenseStatus.valid:
        return 'Activa';
      case LicenseStatus.expired:
        return 'Vencida';
      case LicenseStatus.notActivated:
        return 'No activada';
    }
  }

  String _formatTrialSessions(LicenseSnapshot? snapshot) {
    if (snapshot == null) return 'Verificando';
    if (snapshot.isTrial) return snapshot.remainingTrialSessions.toString();
    if (snapshot.status == LicenseStatus.valid) return 'No aplica';
    return 'No disponible';
  }

  Color _licenseColor(LicenseSnapshot? snapshot) {
    if (snapshot == null) return _muted;
    if (snapshot.isTrial) return _accentGreen;
    switch (snapshot.status) {
      case LicenseStatus.valid:
        return _accentGreen;
      case LicenseStatus.expired:
        return const Color(0xFFB91C1C);
      case LicenseStatus.notActivated:
        return const Color(0xFF92400E);
    }
  }

  String _formatExpiration(DateTime? value) {
    if (value == null) return 'Sin vigencia registrada';
    final day = value.day.toString().padLeft(2, '0');
    final month = value.month.toString().padLeft(2, '0');
    return '$day/$month/${value.year}';
  }

  Future<void> _copyToken() async {
    final token = licenseSnapshot?.token?.trim();
    if (token == null || token.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: token));

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Token copiado')));
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: _atlasBlue,
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF031B3F), Color(0xFF052B64)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F052554),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.asset(
              'assets/app_icon.png',
              width: 62,
              height: 62,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Territorio Atlas',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Sistema Inteligente de Operaci\u00f3n Territorial',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(0xFFDDE7F8),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(List<int> routes) {
    return _AtlasCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _SummaryMetric(
                icon: Icons.route_outlined,
                value: routes.length.toString(),
                label: 'Rutas disponibles',
              ),
            ),
            const VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 16,
              endIndent: 16,
              color: _border,
            ),
            Expanded(
              child: _SummaryMetric(
                icon: Icons.groups_outlined,
                value: summary.totalClients.toString(),
                label: 'Clientes cargados',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoutes(List<int> routes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Rutas de operaci\u00f3n',
          style: TextStyle(
            color: _ink,
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 14),
        ...routes.map((route) {
          final frequencies = extractDistinctFrequenciesForRoute(
            operations,
            route,
          );
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _RouteCard(
              route: route,
              clients: summary.clientsByRoute[route] ?? 0,
              frequencies: frequencies.length,
              onTap: () => chooseFrequencyForRoute(route),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildEmptyState() {
    return _AtlasCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.route_outlined, size: 32, color: _accentBlue),
          const SizedBox(height: 12),
          const Text(
            'No hay operaciones disponibles',
            style: TextStyle(
              color: _ink,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Importa clientes o restaura una copia para continuar con la operaci\u00f3n.',
            style: TextStyle(color: _muted, height: 1.35),
          ),
          const SizedBox(height: 16),
          _buildActions(),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return _AtlasCard(
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _CompactAction(
                icon: Icons.upload_file_outlined,
                title: 'Importar datos',
                color: _accentBlue,
                onTap: openImports,
              ),
            ),
            const VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 12,
              endIndent: 12,
              color: _border,
            ),
            Expanded(
              child: _CompactAction(
                icon: Icons.restore,
                title: 'Restaurar respaldo',
                color: _accentGreen,
                onTap: openRestore,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLicenseFooter() {
    return Column(
      children: [
        _AtlasCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Wrap(
            spacing: 18,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            children: [
              _FooterItem(
                label: 'Estado de licencia',
                value: _formatLicenseStatus(licenseSnapshot),
                color: _licenseColor(licenseSnapshot),
              ),
              _FooterTokenItem(
                value: licenseSnapshot?.displayToken ?? 'Verificando',
                onCopy: licenseSnapshot?.hasToken == true ? _copyToken : null,
              ),
              _FooterItem(
                label: 'Vigencia',
                value: _formatExpiration(licenseSnapshot?.expiration),
              ),
              _FooterItem(
                label: licenseSnapshot?.isTrial == true
                    ? 'Sesiones restantes'
                    : 'Sesiones de prueba',
                value: _formatTrialSessions(licenseSnapshot),
              ),
              _FooterItem(label: 'Versi\u00f3n', value: _atlasVersion),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          _atlasVersion,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _muted,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Container(height: 1, color: _border),
        const SizedBox(height: 14),
        RichText(
          textAlign: TextAlign.center,
          text: const TextSpan(
            style: TextStyle(
              color: _muted,
              fontSize: 13,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
            children: [
              TextSpan(
                text: 'Territorio Atlas es una aplicaci\u00f3n propiedad de ',
              ),
              TextSpan(
                text: 'Juan Carlos Vazquez',
                style: TextStyle(
                  color: _accentBlue,
                  fontWeight: FontWeight.w800,
                ),
              ),
              TextSpan(
                text:
                    '.\nTodos los derechos reservados. Cualquier uso, copia, reproducci\u00f3n,\n'
                    'distribuci\u00f3n o modificaci\u00f3n no autorizada de esta aplicaci\u00f3n\n'
                    'est\u00e1 estrictamente prohibida y ser\u00e1 sancionada conforme a la ley.',
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final routes = extractDistinctRoutes(operations);

    return Scaffold(
      backgroundColor: _background,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
                children: [
                  _buildHeader(),
                  const SizedBox(height: 16),
                  _buildSummary(routes),
                  const SizedBox(height: 28),
                  routes.isEmpty ? _buildEmptyState() : _buildRoutes(routes),
                  const SizedBox(height: 8),
                  if (routes.isNotEmpty) _buildActions(),
                  const SizedBox(height: 28),
                  _buildLicenseFooter(),
                ],
              ),
            ),
    );
  }
}

class _AtlasCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _AtlasCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _SelectOperationScreenState._border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F052554),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _SummaryMetric({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: _SelectOperationScreenState._accentBlue, size: 34),
          const SizedBox(width: 14),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _SelectOperationScreenState._ink,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _SelectOperationScreenState._muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  final int route;
  final int clients;
  final int frequencies;
  final VoidCallback onTap;

  const _RouteCard({
    required this.route,
    required this.clients,
    required this.frequencies,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _SelectOperationScreenState._border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0F052554),
                blurRadius: 15,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: const Color(0xFFE9EEFF),
                  borderRadius: BorderRadius.circular(29),
                ),
                child: const Icon(
                  Icons.alt_route,
                  color: _SelectOperationScreenState._accentBlue,
                  size: 31,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ruta $route',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _SelectOperationScreenState._ink,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _InlineFact(
                          value: clients.toString(),
                          label: 'Clientes asignados',
                        ),
                        Container(
                          width: 1,
                          height: 20,
                          color: _SelectOperationScreenState._border,
                        ),
                        _InlineFact(
                          value: frequencies.toString(),
                          label: 'Frecuencias disponibles',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right,
                color: _SelectOperationScreenState._accentBlue,
                size: 34,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineFact extends StatelessWidget {
  final String value;
  final String label;

  const _InlineFact({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        children: [
          TextSpan(
            text: value,
            style: const TextStyle(
              color: _SelectOperationScreenState._accentBlue,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          TextSpan(
            text: '  $label',
            style: const TextStyle(
              color: _SelectOperationScreenState._muted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactAction extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;
  final VoidCallback onTap;

  const _CompactAction({
    required this.icon,
    required this.title,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 30),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _SelectOperationScreenState._ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterItem extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _FooterItem({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _SelectOperationScreenState._muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color ?? _SelectOperationScreenState._ink,
              fontSize: 13,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterTokenItem extends StatelessWidget {
  final String value;
  final VoidCallback? onCopy;

  const _FooterTokenItem({required this.value, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Token',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _SelectOperationScreenState._muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  softWrap: true,
                  style: const TextStyle(
                    color: _SelectOperationScreenState._ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: 'Copiar token',
                child: IconButton(
                  onPressed: onCopy,
                  icon: const Icon(Icons.copy, size: 16),
                  color: _SelectOperationScreenState._accentBlue,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
