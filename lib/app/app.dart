import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../license/license_gate.dart';
import '../license/license_repository.dart';
import '../license/license_service.dart';
import '../updates/app_update_gate.dart';
import '../updates/app_update_service.dart';

class App extends StatelessWidget {
  const App({super.key});

  static const String licenseUrl =
      'https://raw.githubusercontent.com/charly-40/atlas-license/main/licenses.json';

  @override
  Widget build(BuildContext context) {
    final licenseService = LicenseService(LicenseRepository(licenseUrl));
    final updateService = AppUpdateService();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: AppUpdateGate(
        service: updateService,
        child: LicenseGate(service: licenseService),
      ),
    );
  }
}
