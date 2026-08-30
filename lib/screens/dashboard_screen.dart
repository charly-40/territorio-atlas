import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../controllers/dashboard_controller.dart';
import '../license/license_service.dart';
import '../services/operation_context_service.dart';
import '../widgets/license_banner.dart';
import 'commercial_access_screen.dart';
import 'imports_screen.dart';
import 'offline_maps_screen.dart';
import 'select_operation_screen.dart';

class DashboardScreen extends StatefulWidget {
  final LicenseService licenseService;

  const DashboardScreen({super.key, required this.licenseService});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DashboardController _controller;
  LicenseSnapshot? _licenseSnapshot;
  String _atlasVersion = '';

  static const Color _background = Color(0xFFF8FBFF);
  static const Color _panelBackground = Color(0xFFFFFFFF);
  static const Color _ink = Color(0xFF07142C);
  static const Color _muted = Color(0xFF40506E);
  static const Color _border = Color(0xFFDDE5F0);
  static const Color _blue = Color(0xFF0D58F2);
  static const Color _green = Color(0xFF0B8B51);
  static const Color _orange = Color(0xFFEB6D16);
  static const Color _purple = Color(0xFF7C3FE4);
  static const Color _blueSoft = Color(0xFFEAF1FF);
  static const Color _greenSoft = Color(0xFFEAF7F0);
  static const Color _orangeSoft = Color(0xFFFFF0E5);
  static const Color _purpleSoft = Color(0xFFF1E9FF);

  int _selectedTab = 1;

  bool _isMobile(BuildContext context) {
    return MediaQuery.sizeOf(context).width < 900;
  }

  @override
  void initState() {
    super.initState();
    _controller = DashboardController(licenseService: widget.licenseService);
    _controller.loadStats();
    _loadLicenseSnapshot();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!mounted) return;

    setState(() {
      _atlasVersion = '${packageInfo.version}+${packageInfo.buildNumber}';
    });
  }

  Future<void> _loadLicenseSnapshot() async {
    final token = await widget.licenseService.getToken();
    final status = await widget.licenseService.getStatus();
    final expiration = await widget.licenseService.getExpirationDate();
    final serverDeviceId = await widget.licenseService.getServerDeviceId();
    final trialSessions = await widget.licenseService.getTrialCount();

    if (!mounted) return;

    setState(() {
      _licenseSnapshot = LicenseSnapshot(
        status: status,
        expiration: expiration,
        token: token,
        hasToken: token != null && token.isNotEmpty,
        hasServerDeviceId: serverDeviceId != null && serverDeviceId.isNotEmpty,
        trialSessions: trialSessions,
      );
    });
  }

  String _currentDateLabel() {
    final now = DateTime.now().toLocal();
    return '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
  }

  String get _routeLabel {
    final route = OperationContextService.activeRoute;
    return route == null ? 'Sin ruta' : 'Ruta $route';
  }

  String get _frequencyLabel {
    final frequency = OperationContextService.activeFrequency;
    return frequency == null ? 'Sin frecuencia' : 'Frecuencia $frequency';
  }

  String _formatLicenseLabel() {
    final snapshot = _licenseSnapshot;
    if (snapshot == null) return 'Verificando';
    if (snapshot.isTrial) {
      return 'Prueba (${snapshot.remainingTrialSessions} restantes)';
    }

    switch (snapshot.status) {
      case LicenseStatus.valid:
        return 'Activa';
      case LicenseStatus.expired:
        return 'Vencida';
      case LicenseStatus.notActivated:
        return 'No activada';
    }
  }

  Future<void> _openImports() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImportsScreen(
          controller: _controller,
          licenseService: widget.licenseService,
        ),
      ),
    );
    await _controller.loadStats();
  }

  Future<void> _openOfflineMaps() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const OfflineMapsScreen()),
    );
    await _controller.loadStats();
  }

  Future<void> _openCommercialAccess() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CommercialAccessScreen()),
    );
    await _controller.loadStats();
  }

  void _changeOperation() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SelectOperationScreen(licenseService: widget.licenseService),
      ),
    );
  }

  Widget _buildHeader(String currentDateLabel) {
    final mobile = _isMobile(context);
    final brand = Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Image.asset(
            'assets/app_icon.png',
            width: mobile ? 58 : 68,
            height: mobile ? 58 : 68,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(width: 18),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TERRITORIO ATLAS',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _ink,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Centro de control territorial',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _muted,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final contextBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ContextLine(
          icon: Icons.location_on,
          text: '$_routeLabel  \u2022  $_frequencyLabel',
        ),
        const SizedBox(height: 12),
        _ContextLine(icon: Icons.calendar_month, text: currentDateLabel),
      ],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 18),
      child: mobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                brand,
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: contextBlock),
                    const SizedBox(width: 12),
                    _ChangeOperationButton(onTap: _changeOperation),
                  ],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(flex: 5, child: brand),
                const SizedBox(width: 12),
                Expanded(flex: 4, child: contextBlock),
                const SizedBox(width: 14),
                _ChangeOperationButton(onTap: _changeOperation),
              ],
            ),
    );
  }

  Widget _buildTabs() {
    final mobile = _isMobile(context);
    return _Panel(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Expanded(
            child: _DashboardTab(
              selected: _selectedTab == 0,
              icon: Icons.fact_check_outlined,
              iconColor: _green,
              title: 'PREPARAR',
              subtitle: 'Deja lista tu operaci\u00f3n',
              activeColor: _green,
              compact: mobile,
              onTap: () => setState(() => _selectedTab = 0),
            ),
          ),
          const _TabDivider(),
          Expanded(
            child: _DashboardTab(
              selected: _selectedTab == 1,
              icon: Icons.navigation_outlined,
              iconColor: _blue,
              title: 'OPERACI\u00d3N',
              subtitle: 'Trabajo diario',
              activeColor: _blue,
              compact: mobile,
              onTap: () => setState(() => _selectedTab = 1),
            ),
          ),
          const _TabDivider(),
          Expanded(
            child: _DashboardTab(
              selected: _selectedTab == 2,
              icon: Icons.settings_outlined,
              iconColor: _purple,
              title: 'HERRAMIENTAS',
              subtitle: 'Consultas y recursos',
              activeColor: _purple,
              compact: mobile,
              onTap: () => setState(() => _selectedTab = 2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_selectedTab) {
      case 0:
        return _buildPrepareTab();
      case 2:
        return _buildToolsTab();
      default:
        return _buildOperationTab();
    }
  }

  Widget _buildPrepareTab() {
    final mobile = _isMobile(context);
    const intro = _SectionIntro(
      icon: Icons.fact_check_outlined,
      tint: _greenSoft,
      color: _green,
      title: 'PREPARAR TU OPERACI\u00d3N',
      description:
          'Completa estos pasos para asegurar que tu informaci\u00f3n est\u00e9 actualizada y lista para trabajar.',
    );
    final stepCards = [
      _PrepareStepCard(
        number: 1,
        title: 'Importar datos',
        description: 'Importa la base de datos del FROG y datos territoriales.',
        onTap: _openImports,
      ),
      _PrepareStepCard(
        number: 2,
        title: 'Validaci\u00f3n',
        description: 'Revisa y valida la informaci\u00f3n importada.',
        onTap: () => _controller.openAudit(context),
      ),
      _PrepareStepCard(
        number: 3,
        title: 'Mapas Offline',
        description:
            'Descarga y actualiza mapas para trabajo sin conexi\u00f3n.',
        onTap: _openOfflineMaps,
      ),
      _PrepareStepCard(
        number: 4,
        title: 'Recorridos',
        description:
            'Descarga y verifica los recorridos gu\u00eda disponibles.',
        onTap: () => _controller.openHistory(context),
      ),
    ];

    return Column(
      children: [
        intro,
        const SizedBox(height: 22),
        if (mobile)
          Column(
            children: [
              for (var i = 0; i < stepCards.length; i++) ...[
                stepCards[i],
                if (i < stepCards.length - 1) const SizedBox(height: 16),
              ],
            ],
          )
        else
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 18,
            mainAxisSpacing: 18,
            childAspectRatio: 2.55,
            children: stepCards,
          ),
      ],
    );
  }

  Widget _buildOperationTab() {
    final mobile = _isMobile(context);
    final actionCards = [
      _OperationActionCard(
        number: 1,
        title: 'Seguimiento',
        description: 'Visita y seguimiento de clientes en tu ruta.',
        color: _blue,
        tint: _blueSoft,
        buttonText: 'Ir a Seguimiento',
        onTap: () => _controller.openFollowOperation(context),
      ),
      _OperationActionCard(
        number: 2,
        title: 'Edici\u00f3n Territorial',
        description:
            'Realiza altas, bajas y modificaciones en tu informaci\u00f3n territorial.',
        color: _orange,
        tint: _orangeSoft,
        buttonText: 'Ir a Edici\u00f3n Territorial',
        onTap: () => _controller.openTerritorialEdit(context),
      ),
      _OperationActionCard(
        number: 3,
        title: 'Organizaci\u00f3n Territorial',
        description: 'Ordena tu jornada y genera el documento para FROG.',
        color: _green,
        tint: _greenSoft,
        buttonText: 'Ir a Organizaci\u00f3n',
        onTap: () => _controller.openTerritorialOrganization(context),
      ),
    ];

    return Column(
      children: [
        if (mobile)
          Column(
            children: [
              for (var i = 0; i < actionCards.length; i++) ...[
                actionCards[i],
                if (i < actionCards.length - 1) const SizedBox(height: 16),
              ],
            ],
          )
        else
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 1.55,
            children: actionCards,
          ),
      ],
    );
  }

  Widget _buildToolsTab() {
    const intro = _SectionIntro(
      icon: Icons.settings_outlined,
      tint: _purpleSoft,
      color: _purple,
      title: 'HERRAMIENTAS',
      description:
          'Consulta informaci\u00f3n, genera reportes y administra recursos del sistema.',
    );

    return Column(
      children: [
        intro,
        const SizedBox(height: 22),
        _ToolWideCard(
          number: 1,
          color: _orange,
          tint: _orangeSoft,
          title: 'Cat\u00e1logo',
          description: 'Consulta productos, precios y promociones vigentes.',
          onTap: _openCommercialAccess,
        ),
        const SizedBox(height: 18),
        _ToolWideCard(
          number: 2,
          color: _purple,
          tint: _purpleSoft,
          title: 'Historial de movimientos',
          description:
              'Visualiza y comparte los movimientos territoriales realizados.',
          onTap: () => _controller.openBitacora(context),
        ),
        const SizedBox(height: 18),
        _ToolWideCard(
          number: 3,
          color: _blue,
          tint: _blueSoft,
          title: 'Directorio telefónico',
          description:
              'Conserva y restaura teléfonos por identidad FROG del cliente.',
          onTap: () => _controller.openPhoneDirectory(context),
        ),
        const SizedBox(height: 18),
        _ToolWideCard(
          number: 4,
          color: _green,
          tint: _greenSoft,
          title: 'Respaldos y recuperaci\u00f3n',
          description:
              'Realiza respaldos de tu informaci\u00f3n y recupera datos cuando lo necesites.',
          onTap: () => _controller.openBackupRecovery(context),
        ),
      ],
    );
  }

  Widget _buildFooter({
    required String gpsLabel,
    required String syncLabel,
    required String licenseLabel,
  }) {
    final mobile = _isMobile(context);
    final statuses = [
      _FooterStatus(label: 'GPS:', value: gpsLabel),
      _FooterStatus(label: 'Sincronizaci\u00f3n:', value: syncLabel),
      _FooterStatus(label: 'Licencia:', value: licenseLabel),
    ];

    return Column(
      children: [
        const SizedBox(height: 20),
        const Divider(color: _border, height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: mobile
              ? Wrap(
                  spacing: 18,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    ...statuses,
                    Text(
                      _atlasVersion,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: statuses[0]),
                    const _FooterDivider(),
                    Expanded(child: statuses[1]),
                    const _FooterDivider(),
                    Expanded(child: statuses[2]),
                    const SizedBox(width: 12),
                    Text(
                      _atlasVersion,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
        ),
        const Divider(color: _border, height: 1),
        const SizedBox(height: 16),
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
                style: TextStyle(color: _blue, fontWeight: FontWeight.w800),
              ),
              TextSpan(
                text:
                    '.\nTodos los derechos reservados. Cualquier uso, copia, reproducci\u00f3n, distribuci\u00f3n\n'
                    'o modificaci\u00f3n no autorizada de esta aplicaci\u00f3n est\u00e1 estrictamente prohibida\n'
                    'y ser\u00e1 sancionada conforme a la ley.',
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final currentDateLabel = _currentDateLabel();
        final gpsLabel = OperationContextService.hasContext
            ? 'Listo'
            : 'Pendiente';
        final syncLabel = 'Lista';
        final licenseLabel = _formatLicenseLabel();

        return Scaffold(
          backgroundColor: _background,
          body: SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(currentDateLabel),
                  LicenseBanner(service: widget.licenseService),
                  const SizedBox(height: 12),
                  _buildTabs(),
                  const SizedBox(height: 20),
                  _buildBody(),
                  _buildFooter(
                    gpsLabel: gpsLabel,
                    syncLabel: syncLabel,
                    licenseLabel: licenseLabel,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _Panel({required this.child, this.padding = const EdgeInsets.all(18)});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: _DashboardScreenState._panelBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _DashboardScreenState._border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D07142C),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ContextLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ContextLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: _DashboardScreenState._muted),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _DashboardScreenState._ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChangeOperationButton extends StatelessWidget {
  final VoidCallback onTap;

  const _ChangeOperationButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          width: 96,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _DashboardScreenState._border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D07142C),
                blurRadius: 12,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.swap_horiz,
                color: _DashboardScreenState._ink,
                size: 34,
              ),
              SizedBox(height: 6),
              Text(
                'Cambiar\noperaci\u00f3n',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _DashboardScreenState._ink,
                  fontSize: 12,
                  height: 1.05,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardTab extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Color activeColor;
  final VoidCallback onTap;
  final bool compact;

  const _DashboardTab({
    required this.selected,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.activeColor,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(6, 10, 6, 12)
                : const EdgeInsets.fromLTRB(18, 18, 16, 18),
            child: compact
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: iconColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: Icon(icon, color: iconColor, size: 25),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          title,
                          maxLines: 1,
                          style: TextStyle(
                            color: selected
                                ? activeColor
                                : _DashboardScreenState._muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: selected
                              ? activeColor
                              : _DashboardScreenState._ink,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: iconColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(23),
                        ),
                        child: Icon(icon, color: iconColor, size: 29),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selected
                                    ? activeColor
                                    : _DashboardScreenState._muted,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selected
                                    ? activeColor
                                    : _DashboardScreenState._ink,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          if (selected)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(height: 4, color: activeColor),
            ),
        ],
      ),
    );
  }
}

class _TabDivider extends StatelessWidget {
  const _TabDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 82,
      color: _DashboardScreenState._border,
    );
  }
}

class _SectionIntro extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final Color color;
  final String title;
  final String description;

  const _SectionIntro({
    required this.icon,
    required this.tint,
    required this.color,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        final iconBox = Container(
          width: compact ? 64 : 78,
          height: compact ? 64 : 78,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: color.withValues(alpha: 0.12)),
          ),
          child: Icon(icon, color: color, size: compact ? 34 : 42),
        );
        final textBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!compact) const SizedBox(height: 8),
            Text(
              title,
              softWrap: true,
              style: const TextStyle(
                color: _DashboardScreenState._ink,
                fontSize: 25,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              description,
              softWrap: true,
              style: const TextStyle(
                color: _DashboardScreenState._muted,
                fontSize: 15,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [iconBox, const SizedBox(height: 12), textBlock],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            iconBox,
            const SizedBox(width: 20),
            Expanded(child: textBlock),
          ],
        );
      },
    );
  }
}

class _PrepareStepCard extends StatelessWidget {
  final int number;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _PrepareStepCard({
    required this.number,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$number. $title',
                  style: const TextStyle(
                    color: _DashboardScreenState._ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: const TextStyle(
              color: _DashboardScreenState._muted,
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          _StatusButton(
            label: title,
            color: _DashboardScreenState._green,
            tint: _DashboardScreenState._greenSoft,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

class _StatusButton extends StatelessWidget {
  final String label;
  final Color color;
  final Color tint;
  final VoidCallback onTap;

  const _StatusButton({
    required this.label,
    required this.color,
    required this.tint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: tint,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              Icon(Icons.open_in_new_outlined, color: color, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, color: color, size: 28),
            ],
          ),
        ),
      ),
    );
  }
}

class _OperationActionCard extends StatelessWidget {
  final int number;
  final String title;
  final String description;
  final Color color;
  final Color tint;
  final String buttonText;
  final VoidCallback onTap;

  const _OperationActionCard({
    required this.number,
    required this.title,
    required this.description,
    required this.color,
    required this.tint,
    required this.buttonText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '$number. $title',
                  style: const TextStyle(
                    color: _DashboardScreenState._ink,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: const TextStyle(
              color: _DashboardScreenState._muted,
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          _StatusButton(
            label: buttonText,
            color: color,
            tint: tint,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}

class _ToolWideCard extends StatelessWidget {
  final int number;
  final Color color;
  final Color tint;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _ToolWideCard({
    required this.number,
    required this.color,
    required this.tint,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 900;
    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$number. $title',
          softWrap: true,
          style: const TextStyle(
            color: _DashboardScreenState._ink,
            fontSize: 19,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          description,
          softWrap: true,
          style: const TextStyle(
            color: _DashboardScreenState._muted,
            fontSize: 15,
            height: 1.45,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
    return _Panel(
      padding: const EdgeInsets.all(16),
      child: InkWell(
        onTap: onTap,
        child: mobile
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  textBlock,
                  const SizedBox(height: 14),
                  _StatusButton(
                    label: title,
                    color: color,
                    tint: tint,
                    onTap: onTap,
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: textBlock),
                  const SizedBox(width: 18),
                  SizedBox(
                    width: 240,
                    child: _StatusButton(
                      label: title,
                      color: color,
                      tint: tint,
                      onTap: onTap,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _FooterStatus extends StatelessWidget {
  final String label;
  final String value;

  const _FooterStatus({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.circle, color: _DashboardScreenState._green, size: 11),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(
            color: _DashboardScreenState._ink,
            fontSize: 14,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _DashboardScreenState._ink,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _FooterDivider extends StatelessWidget {
  const _FooterDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      color: _DashboardScreenState._border,
    );
  }
}
