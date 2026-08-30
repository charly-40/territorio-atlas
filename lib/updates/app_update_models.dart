enum AppUpdateCheckStatus { unavailable, available, failed }

enum AppUpdateInstallStatus { launched, permissionRequired, failed }

class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.build,
    required this.mandatory,
    required this.title,
    required this.message,
    required this.releaseTag,
    required this.apkAsset,
  });

  final String version;
  final int build;
  final int mandatory;
  final String title;
  final String message;
  final String releaseTag;
  final String apkAsset;

  bool get isMandatory => mandatory == 1;

  static UpdateManifest parse(Map<String, dynamic> json) {
    final version = _requiredString(json, 'version');
    final build = json['build'];
    final mandatory = json['mandatory'];
    final releaseTag = _requiredString(json, 'releaseTag');
    final apkAsset = _requiredString(json, 'apkAsset');

    if (build is! int || build <= 0) {
      throw const UpdateManifestException('build debe ser entero mayor que 0');
    }

    if (mandatory is! int || (mandatory != 0 && mandatory != 1)) {
      throw const UpdateManifestException('mandatory debe ser entero 0 o 1');
    }

    return UpdateManifest(
      version: version,
      build: build,
      mandatory: mandatory,
      title: _optionalString(json, 'title') ?? 'Nueva version disponible',
      message:
          _optionalString(json, 'message') ?? 'Actualiza Territorio Atlas.',
      releaseTag: releaseTag,
      apkAsset: apkAsset,
    );
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw UpdateManifestException(
        '$key es obligatorio y no puede estar vacio',
      );
    }
    return value.trim();
  }

  static String? _optionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }
}

class UpdateManifestException implements Exception {
  const UpdateManifestException(this.message);

  final String message;

  @override
  String toString() => 'UpdateManifestException: $message';
}

class InstalledAppVersion {
  const InstalledAppVersion({required this.version, required this.build});

  final String version;
  final int build;
}

class GitHubReleaseAsset {
  const GitHubReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sha256,
    required this.size,
  });

  final String name;
  final Uri downloadUrl;
  final String sha256;
  final int size;

  static GitHubReleaseAsset fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final downloadUrl = json['browser_download_url'];
    final digest = json['digest'];
    final size = json['size'];

    if (name is! String || name.trim().isEmpty) {
      throw const UpdateManifestException('asset sin nombre valido');
    }
    if (downloadUrl is! String || downloadUrl.trim().isEmpty) {
      throw UpdateManifestException('asset $name sin browser_download_url');
    }
    if (digest is! String || !digest.startsWith('sha256:')) {
      throw UpdateManifestException(
        'asset $name sin digest sha256 verificable',
      );
    }
    if (size is! int || size <= 0) {
      throw UpdateManifestException('asset $name sin size valido');
    }

    final sha256 = digest.substring('sha256:'.length).trim().toLowerCase();
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(sha256)) {
      throw UpdateManifestException('asset $name tiene digest sha256 invalido');
    }

    return GitHubReleaseAsset(
      name: name.trim(),
      downloadUrl: Uri.parse(downloadUrl.trim()),
      sha256: sha256,
      size: size,
    );
  }
}

class AppUpdateInfo {
  const AppUpdateInfo({required this.installedVersion, required this.manifest});

  final InstalledAppVersion installedVersion;
  final UpdateManifest manifest;

  bool get mandatory => manifest.isMandatory;
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult._({
    required this.status,
    required this.installedVersion,
    this.update,
    this.diagnostic,
  });

  final AppUpdateCheckStatus status;
  final InstalledAppVersion? installedVersion;
  final AppUpdateInfo? update;
  final String? diagnostic;

  bool get hasUpdate => status == AppUpdateCheckStatus.available;

  factory AppUpdateCheckResult.unavailable({
    InstalledAppVersion? installedVersion,
    String? diagnostic,
  }) {
    return AppUpdateCheckResult._(
      status: AppUpdateCheckStatus.unavailable,
      installedVersion: installedVersion,
      diagnostic: diagnostic,
    );
  }

  factory AppUpdateCheckResult.available(AppUpdateInfo update) {
    return AppUpdateCheckResult._(
      status: AppUpdateCheckStatus.available,
      installedVersion: update.installedVersion,
      update: update,
    );
  }

  factory AppUpdateCheckResult.failed({
    InstalledAppVersion? installedVersion,
    required String diagnostic,
  }) {
    return AppUpdateCheckResult._(
      status: AppUpdateCheckStatus.failed,
      installedVersion: installedVersion,
      diagnostic: diagnostic,
    );
  }
}

class AppUpdateInstallResult {
  const AppUpdateInstallResult({required this.status, required this.message});

  final AppUpdateInstallStatus status;
  final String message;
}
