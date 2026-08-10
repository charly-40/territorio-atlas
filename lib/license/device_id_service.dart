import 'package:device_info_plus/device_info_plus.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'dart:io';

class DeviceIdService {
  static Future<String> generate() async {
    final deviceInfo = DeviceInfoPlugin();
    String raw;

    if (Platform.isAndroid) {
      final info = await deviceInfo.androidInfo;
      raw = info.id + info.model + info.brand;
    } else {
      raw = 'unsupported';
    }

    final bytes = utf8.encode(raw);
    return sha256.convert(bytes).toString();
  }
}