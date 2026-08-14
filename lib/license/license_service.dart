import 'license_cache.dart';
import 'license_repository.dart';
import 'device_id_service.dart';

enum LicenseStatus { notActivated, valid, expired }

class LicenseService {
  final LicenseRepository repository;
  final LicenseCache cache;
  bool _trialSessionRegisteredForCurrentEntry = false;

  static const int maxTrialSessions = 5;

  LicenseService(this.repository, [LicenseCache? cache])
    : cache = cache ?? LicenseCache();

  Future<LicenseStatus> _statusFromCache() async {
    final localDeviceId = await DeviceIdService.generate();
    final serverDeviceId = await cache.getServerDeviceId() ?? '';

    if (serverDeviceId.isEmpty) {
      final trialCount = await cache.getTrialCount();
      if (trialCount >= maxTrialSessions) {
        return LicenseStatus.expired;
      }
    } else {
      if (serverDeviceId != localDeviceId) {
        return LicenseStatus.expired;
      }
    }

    final expiresStr = await cache.getExpires();
    if (expiresStr == null || expiresStr.isEmpty) {
      return LicenseStatus.valid;
    }

    final expires = DateTime.tryParse(expiresStr);
    if (expires == null) return LicenseStatus.expired;
    if (expires.isBefore(DateTime.now())) return LicenseStatus.expired;

    return LicenseStatus.valid;
  }

  // ================= ACTIVACIÓN =================

  Future<bool> activate(String token) async {
    final deviceId = await DeviceIdService.generate();
    final data = await repository.fetchLicense(token);

    if (data == null) return false;
    if (data['active'] != true) return false;

    final serverDeviceId = data['device_id']?.toString() ?? '';

    if (serverDeviceId.isNotEmpty && serverDeviceId != deviceId) {
      return false;
    }

    await cache.saveActivation(
      token: token,
      deviceId: deviceId,
      serverDeviceId: serverDeviceId,
      expires: data['expires']?.toString() ?? '',
    );

    return true;
  }

  // ================= ESTADO =================

  Future<LicenseStatus> getStatus() async {
    return getStatusWithRefresh();
  }

  Future<LicenseStatus> getStatusWithRefresh({
    bool forceRefresh = false,
  }) async {
    final token = await cache.getToken();
    if (token == null) {
      return LicenseStatus.notActivated;
    }

    if (!forceRefresh && await cache.validatedToday()) {
      return _statusFromCache();
    }

    Map<String, dynamic>? data;
    try {
      data = await repository.fetchLicense(token);
    } catch (_) {
      data = null;
    }

    if (data == null) {
      final lastServerStr = await cache.getLastServerTime();
      if (lastServerStr == null) return LicenseStatus.expired;

      final lastServer = DateTime.tryParse(lastServerStr);
      if (lastServer == null) return LicenseStatus.expired;

      final diff = DateTime.now().difference(lastServer).inHours;
      if (diff <= 24) {
        return _statusFromCache();
      }

      return LicenseStatus.expired;
    }

    if (data['active'] != true) {
      return LicenseStatus.expired;
    }

    final serverDeviceId = (data['device_id'] ?? '').toString().trim();
    final localDeviceId = await DeviceIdService.generate();

    if (serverDeviceId.isEmpty) {
      final trialCount = await cache.getTrialCount();
      if (trialCount >= maxTrialSessions) {
        return LicenseStatus.expired;
      }
    } else {
      if (serverDeviceId != localDeviceId) {
        return LicenseStatus.expired;
      }
    }

    await cache.saveLicenseData(
      serverDeviceId: serverDeviceId,
      expires: data['expires']?.toString() ?? '',
    );

    final expiresStr = data['expires']?.toString();
    if (expiresStr == null || expiresStr.isEmpty) {
      return LicenseStatus.valid;
    }

    final expires = DateTime.tryParse(expiresStr);
    if (expires == null) return LicenseStatus.expired;

    DateTime? serverDate;
    try {
      serverDate = await repository.fetchServerDate();
    } catch (_) {
      serverDate = null;
    }

    if (serverDate == null) {
      if (expires.isBefore(DateTime.now())) {
        return LicenseStatus.expired;
      }
      return LicenseStatus.valid;
    }

    if (serverDate.isAfter(expires)) {
      return LicenseStatus.expired;
    }

    return LicenseStatus.valid;
  }

  // ================= REGISTRAR SESIÓN EXITOSA (TRIAL) =================

  Future<void> registerSuccessfulSession() async {
    if (_trialSessionRegisteredForCurrentEntry) return;

    final token = await cache.getToken();
    if (token == null) return;

    final serverDeviceId = await cache.getServerDeviceId() ?? '';

    if (serverDeviceId.isEmpty) {
      await cache.incrementTrialSessions();
      _trialSessionRegisteredForCurrentEntry = true;
    }
  }

  // ================= UTILIDADES =================

  Future<DateTime?> getExpirationDate() async {
    final expiresStr = await cache.getExpires();
    if (expiresStr == null || expiresStr.isEmpty) return null;
    return DateTime.tryParse(expiresStr);
  }

  Future<int> getTrialCount() async {
    return cache.getTrialCount();
  }

  Future<bool> isValid() async {
    final status = await getStatus();
    return status == LicenseStatus.valid;
  }

  Future<bool> revalidateNow() async {
    final status = await getStatusWithRefresh(forceRefresh: true);
    return status == LicenseStatus.valid;
  }

  Future<String> getDeviceId() async {
    return await DeviceIdService.generate();
  }

  Future<String?> getToken() async {
    return cache.getToken();
  }

  Future<String?> getServerDeviceId() async {
    return cache.getServerDeviceId();
  }
}
