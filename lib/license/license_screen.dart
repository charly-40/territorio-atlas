import 'package:flutter/material.dart';
import '../controllers/license_controller.dart';
import '../controllers/license_coordinator.dart';
import 'license_service.dart';

class LicenseScreen extends StatefulWidget {
  final LicenseService licenseService;

  const LicenseScreen({super.key, required this.licenseService});

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  final TextEditingController _controller = TextEditingController();
  late final LicenseController _controllerState;
  final LicenseCoordinator _coordinator = LicenseCoordinator();

  @override
  void initState() {
    super.initState();
    _controllerState = LicenseController(licenseService: widget.licenseService);
    _controllerState.loadTrialInfo();
  }

  @override
  void dispose() {
    _controller.dispose();
    _controllerState.dispose();
    super.dispose();
  }

  Future<void> activateLicense() async {
    final success = await _controllerState.activateLicense(_controller.text);
    if (!mounted) return;

    if (!success) return;

    final authorized = await widget.licenseService.revalidateNow();
    if (!mounted) return;

    if (!authorized) {
      _controllerState.setError('Licencia vencida o sin sesiones disponibles');
      return;
    }

    await widget.licenseService.registerSuccessfulSession();
    if (!mounted) return;

    await _coordinator.navigateToDashboard(context, widget.licenseService);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controllerState,
      builder: (context, child) {
        return Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Modo prueba', style: TextStyle(fontSize: 22)),
                    const SizedBox(height: 12),

                    Text(
                      'Accesos usados: ${_controllerState.trialCount} / ${LicenseService.maxTrialSessions}',
                      style: const TextStyle(color: Colors.orange),
                    ),

                    const SizedBox(height: 16),

                    if (_controllerState.deviceId != null)
                      Column(
                        children: [
                          const Text(
                            'Envíe este ID para activar su licencia:',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          SelectableText(
                            _controllerState.deviceId!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),

                    const SizedBox(height: 24),

                    const Divider(),

                    const SizedBox(height: 16),

                    const Text(
                      'Activación manual',
                      style: TextStyle(fontSize: 18),
                    ),

                    const SizedBox(height: 16),

                    TextField(
                      controller: _controller,
                      decoration: const InputDecoration(
                        labelText: 'Token de licencia',
                      ),
                    ),

                    const SizedBox(height: 20),

                    if (_controllerState.error != null)
                      Text(
                        _controllerState.error!,
                        style: const TextStyle(color: Colors.red),
                      ),

                    const SizedBox(height: 10),

                    ElevatedButton(
                      onPressed: _controllerState.loading
                          ? null
                          : activateLicense,
                      child: _controllerState.loading
                          ? const CircularProgressIndicator()
                          : const Text('Activar'),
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
