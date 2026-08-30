import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app_update_config.dart';
import 'app_update_installer.dart';
import 'app_update_models.dart';

class AppUpdateService {
  AppUpdateService({
    this.config = AppUpdateConfig.production,
    http.Client? client,
    AppUpdateInstaller installer = const AppUpdateInstaller(),
  }) : _client = client ?? http.Client(),
       _installer = installer;

  final AppUpdateConfig config;
  final http.Client _client;
  final AppUpdateInstaller _installer;

  static const _timeout = Duration(seconds: 12);
  static const _githubHeaders = {
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  Future<InstalledAppVersion> installedVersion() async {
    final info = await PackageInfo.fromPlatform();
    final build = int.tryParse(info.buildNumber.trim());
    final installed = InstalledAppVersion(
      version: info.version,
      build: build ?? 0,
    );
    debugPrint(
      '[APP_UPDATE] installed version=${installed.version} '
      'build=${installed.build}',
    );
    return installed;
  }

  Future<AppUpdateCheckResult> checkForUpdate() async {
    InstalledAppVersion? installed;
    debugPrint('[APP_UPDATE] checkForUpdate START');
    try {
      await cleanCachedDownloads();
      installed = await installedVersion();
      if (installed.build <= 0) {
        debugPrint('[APP_UPDATE] result=FAILED error=Build instalado invalido');
        debugPrint('[APP_UPDATE] checkForUpdate END result=FAILED');
        return AppUpdateCheckResult.failed(
          installedVersion: installed,
          diagnostic: 'Build instalado invalido: ${installed.build}',
        );
      }

      final manifest = await _fetchManifest();
      debugPrint(
        '[APP_UPDATE] comparing installed.build=${installed.build} '
        'remote.build=${manifest.build}',
      );
      if (manifest.build <= installed.build) {
        debugPrint('[APP_UPDATE] result=UNAVAILABLE');
        debugPrint('[APP_UPDATE] checkForUpdate END result=UNAVAILABLE');
        return AppUpdateCheckResult.unavailable(
          installedVersion: installed,
          diagnostic:
              'Build remoto ${manifest.build} <= instalado ${installed.build}',
        );
      }

      debugPrint('[APP_UPDATE] result=AVAILABLE');
      debugPrint('[APP_UPDATE] checkForUpdate END result=AVAILABLE');
      return AppUpdateCheckResult.available(
        AppUpdateInfo(installedVersion: installed, manifest: manifest),
      );
    } catch (error, stack) {
      final diagnostic = 'Update check error: $error';
      // Diagnostico local: no se considera update valida si el chequeo falla.
      debugPrint(
        '[APP_UPDATE] result=FAILED '
        'error=${error.runtimeType}: $error',
      );
      debugPrint('$diagnostic\n$stack');
      debugPrint('[APP_UPDATE] checkForUpdate END result=FAILED');
      return AppUpdateCheckResult.failed(
        installedVersion: installed,
        diagnostic: diagnostic,
      );
    }
  }

  Future<AppUpdateInstallResult> downloadVerifyAndInstall(
    AppUpdateInfo update,
  ) async {
    File? apkFile;
    try {
      final asset = await _fetchReleaseAsset(update.manifest);
      apkFile = await _downloadAsset(asset);
      final verified = await _verifySha256(apkFile, asset.sha256);
      if (!verified) {
        await _safeDelete(apkFile);
        return const AppUpdateInstallResult(
          status: AppUpdateInstallStatus.failed,
          message: 'SHA-256 incorrecto. La actualizacion fue rechazada.',
        );
      }
      return _installer.installApk(apkFile);
    } catch (error, stack) {
      if (apkFile != null) await _safeDelete(apkFile);
      final diagnostic = 'Update install error: $error';
      debugPrint('$diagnostic\n$stack');
      return AppUpdateInstallResult(
        status: AppUpdateInstallStatus.failed,
        message: diagnostic,
      );
    }
  }

  Future<void> openInstallPermissionSettings() {
    return _installer.openInstallPermissionSettings();
  }

  Future<void> cleanCachedDownloads() async {
    final cacheDir = await getTemporaryDirectory();
    await _cleanOldDownloads(Directory(p.join(cacheDir.path, 'ta_updates')));
  }

  Future<UpdateManifest> _fetchManifest() async {
    debugPrint('[APP_UPDATE] fetching manifest: ${config.manifestUri}');
    final response = await _client.get(config.manifestUri).timeout(_timeout);
    debugPrint('[APP_UPDATE] manifest HTTP status=${response.statusCode}');
    debugPrint('[APP_UPDATE] manifest body=${_compactLogBody(response.body)}');
    if (response.statusCode != 200) {
      throw UpdateManifestException(
        'update.json respondio HTTP ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateManifestException('update.json no es un objeto JSON');
    }

    final manifest = UpdateManifest.parse(decoded);
    debugPrint(
      '[APP_UPDATE] manifest version=${manifest.version} '
      'build=${manifest.build} mandatory=${manifest.mandatory} '
      'releaseTag=${manifest.releaseTag} apkAsset=${manifest.apkAsset}',
    );
    return manifest;
  }

  String _compactLogBody(String body) {
    final compact = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= 500) return compact;
    return '${compact.substring(0, 500)}...';
  }

  Future<GitHubReleaseAsset> _fetchReleaseAsset(UpdateManifest manifest) async {
    final uri = config.releaseByTagUri(manifest.releaseTag);
    final response = await _client
        .get(uri, headers: _githubHeaders)
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw UpdateManifestException(
        'Release ${manifest.releaseTag} respondio HTTP ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateManifestException('Release GitHub invalida');
    }

    final assets = decoded['assets'];
    if (assets is! List) {
      throw const UpdateManifestException('Release sin lista de assets');
    }

    for (final asset in assets) {
      if (asset is! Map<String, dynamic>) continue;
      if (asset['name'] == manifest.apkAsset) {
        return GitHubReleaseAsset.fromJson(asset);
      }
    }

    throw UpdateManifestException(
      'APK ${manifest.apkAsset} no existe en ${manifest.releaseTag}',
    );
  }

  Future<File> _downloadAsset(GitHubReleaseAsset asset) async {
    final cacheDir = await getTemporaryDirectory();
    final updatesDir = Directory(p.join(cacheDir.path, 'ta_updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    await _cleanOldDownloads(updatesDir);

    final file = File(p.join(updatesDir.path, asset.name));
    final request = http.Request('GET', asset.downloadUrl);
    final response = await _client.send(request).timeout(_timeout);
    if (response.statusCode != 200) {
      throw UpdateManifestException(
        'Descarga APK respondio HTTP ${response.statusCode}',
      );
    }

    final sink = file.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(_timeout)) {
        received += chunk.length;
        sink.add(chunk);
      }
    } finally {
      await sink.close();
    }

    if (received != asset.size) {
      await _safeDelete(file);
      throw UpdateManifestException(
        'Descarga incompleta: $received de ${asset.size} bytes',
      );
    }

    return file;
  }

  Future<bool> _verifySha256(File file, String expected) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase() == expected.toLowerCase();
  }

  Future<void> _cleanOldDownloads(Directory directory) async {
    if (!await directory.exists()) return;
    await for (final entity in directory.list()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.apk')) {
        await _safeDelete(entity);
      }
    }
  }

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // La limpieza no debe ocultar el error principal de actualizacion.
    }
  }
}
