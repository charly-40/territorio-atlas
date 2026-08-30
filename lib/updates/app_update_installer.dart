import 'dart:io';

import 'package:flutter/services.dart';

import 'app_update_models.dart';

class AppUpdateInstaller {
  const AppUpdateInstaller();

  static const MethodChannel _channel = MethodChannel('tracker_osm/app_update');

  Future<AppUpdateInstallResult> installApk(File apkFile) async {
    if (!Platform.isAndroid) {
      return const AppUpdateInstallResult(
        status: AppUpdateInstallStatus.failed,
        message: 'La instalacion automatica solo esta disponible en Android.',
      );
    }

    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'installApk',
        {'path': apkFile.path},
      );
      final status = result?['status']?.toString();
      final message = result?['message']?.toString() ?? '';

      if (status == 'launched') {
        return AppUpdateInstallResult(
          status: AppUpdateInstallStatus.launched,
          message: message.isEmpty ? 'Instalador abierto.' : message,
        );
      }

      if (status == 'permissionRequired') {
        return AppUpdateInstallResult(
          status: AppUpdateInstallStatus.permissionRequired,
          message: message.isEmpty
              ? 'Android requiere autorizar instalaciones de esta app.'
              : message,
        );
      }

      return AppUpdateInstallResult(
        status: AppUpdateInstallStatus.failed,
        message: message.isEmpty ? 'No se pudo abrir el instalador.' : message,
      );
    } on PlatformException catch (error) {
      return AppUpdateInstallResult(
        status: AppUpdateInstallStatus.failed,
        message: error.message ?? error.code,
      );
    }
  }

  Future<void> openInstallPermissionSettings() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('openInstallPermissionSettings');
  }
}
