import 'dart:io';

import 'package:path/path.dart' as p;

class CommercialDatabaseIdentity {
  final String mobilePin;
  final String routeCode;

  const CommercialDatabaseIdentity({
    required this.mobilePin,
    required this.routeCode,
  });

  String get normalizedMobilePin => mobilePin.trim();

  String get normalizedRouteCode => routeCode.trim();

  String get expectedFileName {
    return CommercialDatabaseLocator.buildExpectedFileName(
      mobilePin: normalizedMobilePin,
      routeCode: normalizedRouteCode,
    );
  }
}

enum CommercialDatabaseLocationStatus {
  found,
  notFound,
  invalidInput,
  storageUnavailable,
}

class CommercialDatabaseLocationResult {
  final CommercialDatabaseLocationStatus status;
  final String expectedFileName;
  final String? resolvedPath;
  final String? storageRoot;
  final String? failureReason;

  const CommercialDatabaseLocationResult._({
    required this.status,
    required this.expectedFileName,
    this.resolvedPath,
    this.storageRoot,
    this.failureReason,
  });

  factory CommercialDatabaseLocationResult.found({
    required String expectedFileName,
    required String resolvedPath,
    required String storageRoot,
  }) {
    return CommercialDatabaseLocationResult._(
      status: CommercialDatabaseLocationStatus.found,
      expectedFileName: expectedFileName,
      resolvedPath: resolvedPath,
      storageRoot: storageRoot,
    );
  }

  factory CommercialDatabaseLocationResult.notFound({
    required String expectedFileName,
    required String resolvedPath,
    required String storageRoot,
  }) {
    return CommercialDatabaseLocationResult._(
      status: CommercialDatabaseLocationStatus.notFound,
      expectedFileName: expectedFileName,
      resolvedPath: resolvedPath,
      storageRoot: storageRoot,
      failureReason: 'La base operacional FROID esperada no existe.',
    );
  }

  factory CommercialDatabaseLocationResult.invalidInput({
    required String expectedFileName,
    required String failureReason,
    String? storageRoot,
  }) {
    return CommercialDatabaseLocationResult._(
      status: CommercialDatabaseLocationStatus.invalidInput,
      expectedFileName: expectedFileName,
      storageRoot: storageRoot,
      failureReason: failureReason,
    );
  }

  factory CommercialDatabaseLocationResult.storageUnavailable({
    required String expectedFileName,
    required String storageRoot,
    required String failureReason,
  }) {
    return CommercialDatabaseLocationResult._(
      status: CommercialDatabaseLocationStatus.storageUnavailable,
      expectedFileName: expectedFileName,
      storageRoot: storageRoot,
      failureReason: failureReason,
    );
  }

  bool get isFound => status == CommercialDatabaseLocationStatus.found;
}

class CommercialDatabaseLocator {
  static const standardStorageRoots = [
    '/storage/emulated/0/Froid',
    '/storage/emulated/0/froid',
  ];

  final String storageRoot;

  const CommercialDatabaseLocator({required this.storageRoot});

  static String buildExpectedFileName({
    required String mobilePin,
    required String routeCode,
  }) {
    return 'FROID_${mobilePin.trim()}_${routeCode.trim()}.db';
  }

  Future<CommercialDatabaseLocationResult> locate(
    CommercialDatabaseIdentity identity,
  ) async {
    final normalizedRoot = storageRoot.trim();
    final mobilePin = identity.normalizedMobilePin;
    final routeCode = identity.normalizedRouteCode;
    final expectedFileName = buildExpectedFileName(
      mobilePin: mobilePin,
      routeCode: routeCode,
    );

    final identityError = _validateIdentity(mobilePin, routeCode);
    if (identityError != null) {
      return CommercialDatabaseLocationResult.invalidInput(
        expectedFileName: expectedFileName,
        storageRoot: normalizedRoot.isEmpty ? null : normalizedRoot,
        failureReason: identityError,
      );
    }

    if (normalizedRoot.isEmpty) {
      return CommercialDatabaseLocationResult.storageUnavailable(
        expectedFileName: expectedFileName,
        storageRoot: normalizedRoot,
        failureReason: 'La raiz de almacenamiento FROID no esta configurada.',
      );
    }

    final rootDirectory = Directory(normalizedRoot);
    try {
      if (!await rootDirectory.exists()) {
        return CommercialDatabaseLocationResult.storageUnavailable(
          expectedFileName: expectedFileName,
          storageRoot: normalizedRoot,
          failureReason: 'La raiz de almacenamiento FROID no existe.',
        );
      }
    } on FileSystemException catch (error) {
      return CommercialDatabaseLocationResult.storageUnavailable(
        expectedFileName: expectedFileName,
        storageRoot: normalizedRoot,
        failureReason: error.message,
      );
    }

    final resolvedPath = p.join(normalizedRoot, expectedFileName);
    final databaseFile = File(resolvedPath);

    try {
      if (await databaseFile.exists()) {
        return CommercialDatabaseLocationResult.found(
          expectedFileName: expectedFileName,
          resolvedPath: resolvedPath,
          storageRoot: normalizedRoot,
        );
      }
    } on FileSystemException catch (error) {
      return CommercialDatabaseLocationResult.storageUnavailable(
        expectedFileName: expectedFileName,
        storageRoot: normalizedRoot,
        failureReason: error.message,
      );
    }

    return CommercialDatabaseLocationResult.notFound(
      expectedFileName: expectedFileName,
      resolvedPath: resolvedPath,
      storageRoot: normalizedRoot,
    );
  }

  String? _validateIdentity(String mobilePin, String routeCode) {
    if (mobilePin.isEmpty) {
      return 'El mobilePin no puede estar vacio.';
    }
    if (routeCode.isEmpty) {
      return 'El codigo de ruta no puede estar vacio.';
    }
    if (_containsPathSeparator(mobilePin) ||
        _containsPathSeparator(routeCode)) {
      return 'La identidad de la BD FROID no puede contener separadores de ruta.';
    }
    return null;
  }

  bool _containsPathSeparator(String value) {
    return value.contains('/') || value.contains(r'\');
  }
}
