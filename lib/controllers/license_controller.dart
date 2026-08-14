import 'package:flutter/material.dart';
import '../license/license_service.dart';

class LicenseController extends ChangeNotifier {
  final LicenseService licenseService;

  bool loading = false;
  String? error;
  int trialCount = 0;
  String? deviceId;
  DateTime? expiration;

  LicenseController({required this.licenseService});

  void setError(String message) {
    error = message;
    notifyListeners();
  }

  Future<void> loadTrialInfo() async {
    try {
      final count = await licenseService.getTrialCount();
      final id = await licenseService.getDeviceId();

      trialCount = count;
      deviceId = id;
      notifyListeners();
    } catch (err) {
      debugPrint('LicenseController.loadTrialInfo error: $err');
    }
  }

  Future<bool> activateLicense(String token) async {
    loading = true;
    error = null;
    notifyListeners();

    try {
      final success = await licenseService.activate(token.trim());
      if (!success) {
        error = 'Licencia inválida o no autorizada para este dispositivo';
      }
      return success;
    } catch (err) {
      error = 'Error al activar la licencia';
      debugPrint('LicenseController.activateLicense error: $err');
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> loadBlockedInfo() async {
    try {
      expiration = await licenseService.getExpirationDate();
      deviceId = await licenseService.getDeviceId();
      notifyListeners();
    } catch (err) {
      debugPrint('LicenseController.loadBlockedInfo error: $err');
    }
  }

  Future<bool> retryValidation() async {
    try {
      return await licenseService.revalidateNow();
    } catch (err) {
      debugPrint('LicenseController.retryValidation error: $err');
      return false;
    }
  }
}
