import 'package:flutter/material.dart';
import '../screens/dashboard_screen.dart';
import '../license/license_service.dart';

class LicenseCoordinator {
  Future<void> navigateToDashboard(
    BuildContext context,
    LicenseService licenseService,
  ) async {
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => DashboardScreen(licenseService: licenseService),
      ),
      (route) => false,
    );
  }
}
