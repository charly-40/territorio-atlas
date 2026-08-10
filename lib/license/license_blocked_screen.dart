import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../controllers/license_controller.dart';
import '../controllers/license_coordinator.dart';
import 'license_service.dart';

class LicenseBlockedScreen extends StatefulWidget {
  final LicenseService service;

  const LicenseBlockedScreen({super.key, required this.service});

  @override
  State<LicenseBlockedScreen> createState() => _LicenseBlockedScreenState();
}

class _LicenseBlockedScreenState extends State<LicenseBlockedScreen> {
  late final LicenseController _controllerState;
  final LicenseCoordinator _coordinator = LicenseCoordinator();

  @override
  void initState() {
    super.initState();
    _controllerState = LicenseController(licenseService: widget.service);
    _controllerState.loadBlockedInfo();
  }

  @override
  void dispose() {
    _controllerState.dispose();
    super.dispose();
  }

  Future<void> _copyId() async {
    if (_controllerState.deviceId == null) return;

    await Clipboard.setData(ClipboardData(text: _controllerState.deviceId!));

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('ID copiado')));
  }

  Future<void> _retry() async {
    final valid = await _controllerState.retryValidation();
    if (!mounted) return;

    if (valid) {
      await _coordinator.navigateToDashboard(context, widget.service);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controllerState,
      builder: (context, child) {
        return Scaffold(
          backgroundColor: Colors.red.shade900,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock, size: 60, color: Colors.white),
                    const SizedBox(height: 20),
                    const Text(
                      'Licencia bloqueada',
                      style: TextStyle(fontSize: 22, color: Colors.white),
                    ),
                    const SizedBox(height: 10),

                    if (_controllerState.expiration != null)
                      Text(
                        'Expiró el: ${_controllerState.expiration!.toLocal()}',
                        style: const TextStyle(color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),

                    const SizedBox(height: 20),

                    const Text(
                      'Envíe este ID para activar su licencia:',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),

                    const SizedBox(height: 8),

                    SelectableText(
                      _controllerState.deviceId ?? '',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),

                    const SizedBox(height: 10),

                    ElevatedButton(
                      onPressed: _copyId,
                      child: const Text('Copiar ID'),
                    ),

                    const SizedBox(height: 24),

                    ElevatedButton(
                      onPressed: _retry,
                      child: const Text('Reintentar validación'),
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
