import 'package:shared_preferences/shared_preferences.dart';

class LicenseCache {
  static const String _tokenKey = 'token';
  static const String _deviceIdKey = 'device_id';
  static const String _serverDeviceIdKey = 'server_device_id';
  static const String _expiresKey = 'expires';
  static const String _lastServerTimeKey = 'last_server_time';
  static const String _lastValidationDateKey = 'last_validation_date';
  static const String _trialSessionsKey = 'trial_sessions';

  Future<SharedPreferences> get _prefs async {
    return SharedPreferences.getInstance();
  }

  Future<String?> getToken() async {
    final prefs = await _prefs;
    return prefs.getString(_tokenKey);
  }

  Future<String?> getDeviceId() async {
    final prefs = await _prefs;
    return prefs.getString(_deviceIdKey);
  }

  Future<String?> getServerDeviceId() async {
    final prefs = await _prefs;
    return prefs.getString(_serverDeviceIdKey);
  }

  Future<String?> getExpires() async {
    final prefs = await _prefs;
    return prefs.getString(_expiresKey);
  }

  Future<String?> getLastServerTime() async {
    final prefs = await _prefs;
    return prefs.getString(_lastServerTimeKey);
  }

  Future<int> getTrialCount() async {
    final prefs = await _prefs;
    return prefs.getInt(_trialSessionsKey) ?? 0;
  }

  Future<bool> validatedToday() async {
    final prefs = await _prefs;
    final lastValidationDate = prefs.getString(_lastValidationDateKey);
    return lastValidationDate == _todayDateKey();
  }

  Future<void> markValidatedToday() async {
    final prefs = await _prefs;
    await prefs.setString(_lastValidationDateKey, _todayDateKey());
  }

  Future<void> saveActivation({
    required String token,
    required String deviceId,
    required String serverDeviceId,
    required String expires,
  }) async {
    final prefs = await _prefs;
    await prefs.setString(_tokenKey, token);
    await prefs.setString(_deviceIdKey, deviceId);
    await prefs.setString(_serverDeviceIdKey, serverDeviceId);
    await prefs.setString(_expiresKey, expires);
    await prefs.setString(_lastServerTimeKey, DateTime.now().toIso8601String());
    await markValidatedToday();
    await prefs.remove(_trialSessionsKey);
  }

  Future<void> saveLicenseData({
    required String serverDeviceId,
    required String expires,
  }) async {
    final prefs = await _prefs;
    await prefs.setString(_serverDeviceIdKey, serverDeviceId);
    await prefs.setString(_expiresKey, expires);
    await prefs.setString(_lastServerTimeKey, DateTime.now().toIso8601String());
    await markValidatedToday();
  }

  Future<void> incrementTrialSessions() async {
    final prefs = await _prefs;
    final trialCount = prefs.getInt(_trialSessionsKey) ?? 0;
    await prefs.setInt(_trialSessionsKey, trialCount + 1);
  }

  String _todayDateKey() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }
}
