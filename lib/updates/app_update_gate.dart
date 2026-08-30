import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_update_models.dart';
import 'app_update_service.dart';

class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({super.key, required this.service, required this.child});

  final AppUpdateService service;
  final Widget child;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> {
  AppUpdateCheckResult? _checkResult;
  AppUpdateInstallResult? _installResult;
  bool _checking = true;
  bool _installing = false;
  bool _optionalDeferred = false;

  @override
  void initState() {
    super.initState();
    _checkForUpdates();
  }

  Future<void> _checkForUpdates() async {
    final result = await widget.service.checkForUpdate();
    if (!mounted) return;
    setState(() {
      _checkResult = result;
      _checking = false;
    });
  }

  Future<void> _startInstall(AppUpdateInfo update) async {
    setState(() {
      _installing = true;
      _installResult = null;
    });

    final result = await widget.service.downloadVerifyAndInstall(update);
    if (!mounted) return;

    setState(() {
      _installing = false;
      _installResult = result;
    });

    if (!update.mandatory && result.status != AppUpdateInstallStatus.launched) {
      await _showOptionalInstallIssue(result);
    }
  }

  Future<void> _openInstallSettings() async {
    await widget.service.openInstallPermissionSettings();
  }

  void _deferOptionalUpdate() {
    setState(() {
      _optionalDeferred = true;
    });
  }

  Future<void> _showOptionalInstallIssue(AppUpdateInstallResult result) async {
    if (result.status != AppUpdateInstallStatus.permissionRequired) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message)));
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permiso requerido'),
        content: Text(result.message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await _openInstallSettings();
            },
            child: const Text('Autorizar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final update = _checkResult?.update;
    if (update == null) {
      return widget.child;
    }

    if (!update.mandatory && _optionalDeferred) {
      return widget.child;
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.system_update_alt,
                    size: 56,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    update.manifest.title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  _UpdateDialogContent(update: update),
                  const SizedBox(height: 20),
                  if (_installResult != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _installResult!.message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color:
                              _installResult!.status ==
                                  AppUpdateInstallStatus.failed
                              ? Theme.of(context).colorScheme.error
                              : AppTheme.ink,
                        ),
                      ),
                    ),
                  FilledButton.icon(
                    onPressed: _installing ? null : () => _startInstall(update),
                    icon: _installing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download),
                    label: Text(_installing ? 'Descargando...' : 'Actualizar'),
                  ),
                  if (!update.mandatory) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _installing ? null : _deferOptionalUpdate,
                      child: const Text('Mas tarde'),
                    ),
                  ],
                  if (_installResult?.status ==
                      AppUpdateInstallStatus.permissionRequired)
                    TextButton(
                      onPressed: _openInstallSettings,
                      child: const Text('Autorizar instalacion'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateDialogContent extends StatelessWidget {
  const _UpdateDialogContent({required this.update});

  final AppUpdateInfo update;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(update.manifest.message),
        const SizedBox(height: 12),
        Text(
          'Version instalada: ${update.installedVersion.version}+'
          '${update.installedVersion.build}',
        ),
        Text(
          'Version disponible: ${update.manifest.version}+'
          '${update.manifest.build}',
        ),
        if (update.mandatory) ...[
          const SizedBox(height: 12),
          Text(
            'Esta actualizacion es obligatoria para continuar.',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}
