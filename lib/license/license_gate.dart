import 'package:flutter/material.dart';
import 'license_service.dart';
import 'license_blocked_screen.dart';
import 'license_screen.dart';
import '../screens/splash_screen.dart';

class LicenseGate extends StatefulWidget {
  final LicenseService service;

  const LicenseGate({super.key, required this.service});

  @override
  State<LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<LicenseGate> {
  LicenseStatus? _status;

  @override
  void initState() {
    super.initState();
    _checkLicense();
  }

  Future<void> _checkLicense() async {
    try {
      final status = await widget.service.getStatus();
      if (status == LicenseStatus.valid) {
        await widget.service.registerSuccessfulSession();
      }
      if (!mounted) return;
      setState(() => _status = status);
    } catch (error, stack) {
      // Fallback a un estado de licencia no activada en caso de error inesperado.
      if (!mounted) return;
      setState(() => _status = LicenseStatus.notActivated);
      debugPrint('LicenseGate error: $error\n$stack');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_status == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_status == LicenseStatus.valid) {
      return SplashScreen(licenseService: widget.service);
    }

    if (_status == LicenseStatus.expired) {
      return LicenseBlockedScreen(service: widget.service);
    }

    return LicenseScreen(licenseService: widget.service);
  }
}
