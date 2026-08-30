import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'commercial_database_locator.dart';

enum CommercialDatabaseValidationStatus {
  valid,
  notFound,
  invalidSqlite,
  integrityFailure,
  notOperationalDatabase,
  accessError,
}

class CommercialDatabaseValidationResult {
  final CommercialDatabaseValidationStatus status;
  final String expectedFileName;
  final String? path;
  final bool isValidSqlite;
  final String? integrityCheckResult;
  final List<String> detectedTables;
  final List<String> fundamentalTablesDetected;
  final List<String> auxiliaryTablesDetected;
  final List<String> missingFundamentalTables;
  final String? failureReason;

  const CommercialDatabaseValidationResult._({
    required this.status,
    required this.expectedFileName,
    required this.path,
    required this.isValidSqlite,
    required this.integrityCheckResult,
    required this.detectedTables,
    required this.fundamentalTablesDetected,
    required this.auxiliaryTablesDetected,
    required this.missingFundamentalTables,
    required this.failureReason,
  });

  factory CommercialDatabaseValidationResult.valid({
    required String expectedFileName,
    required String path,
    required String integrityCheckResult,
    required List<String> detectedTables,
    required List<String> fundamentalTablesDetected,
    required List<String> auxiliaryTablesDetected,
    required List<String> missingFundamentalTables,
  }) {
    return CommercialDatabaseValidationResult._(
      status: CommercialDatabaseValidationStatus.valid,
      expectedFileName: expectedFileName,
      path: path,
      isValidSqlite: true,
      integrityCheckResult: integrityCheckResult,
      detectedTables: detectedTables,
      fundamentalTablesDetected: fundamentalTablesDetected,
      auxiliaryTablesDetected: auxiliaryTablesDetected,
      missingFundamentalTables: missingFundamentalTables,
      failureReason: null,
    );
  }

  factory CommercialDatabaseValidationResult.failure({
    required CommercialDatabaseValidationStatus status,
    required String expectedFileName,
    required String? path,
    required bool isValidSqlite,
    required String? integrityCheckResult,
    required List<String> detectedTables,
    required List<String> fundamentalTablesDetected,
    required List<String> auxiliaryTablesDetected,
    required List<String> missingFundamentalTables,
    required String failureReason,
  }) {
    return CommercialDatabaseValidationResult._(
      status: status,
      expectedFileName: expectedFileName,
      path: path,
      isValidSqlite: isValidSqlite,
      integrityCheckResult: integrityCheckResult,
      detectedTables: detectedTables,
      fundamentalTablesDetected: fundamentalTablesDetected,
      auxiliaryTablesDetected: auxiliaryTablesDetected,
      missingFundamentalTables: missingFundamentalTables,
      failureReason: failureReason,
    );
  }

  bool get isValid => status == CommercialDatabaseValidationStatus.valid;
}

class CommercialDatabaseValidator {
  static const _sqliteHeader = 'SQLite format 3';

  static const List<String> fundamentalOperationalTables = [
    'CTE_CLIENTE',
    'PRO_PRODUCTO',
    'PRO_PORTAFOLIO',
    'PRO_MULTIPLO',
    'VTA_PRECIODET',
  ];

  static const List<String> auxiliaryOperationalTables = [
    'PED_CLIENTEENC',
    'PED_CLIENTEDET',
    'SYS_VISITA',
    'VTA_DESCUENTOS',
    'VTA_DSCDETPRO',
    'VTA_DSCDLP',
    'VTA_COMBOS',
    'VTA_FILTROS_COMBOS',
    'VTA_PROMOCIONES',
    'VTA_FILTROSPROMO',
    'CTE_IMPUESTO',
    'CFG_NOVENTA',
  ];

  const CommercialDatabaseValidator();

  Future<CommercialDatabaseValidationResult> validate(
    CommercialDatabaseLocationResult location,
  ) async {
    if (location.status == CommercialDatabaseLocationStatus.notFound) {
      return _failureFromLocation(
        location,
        CommercialDatabaseValidationStatus.notFound,
        location.failureReason ??
            'La base operacional FROID no fue localizada.',
      );
    }

    if (location.status != CommercialDatabaseLocationStatus.found ||
        location.resolvedPath == null) {
      return _failureFromLocation(
        location,
        CommercialDatabaseValidationStatus.accessError,
        location.failureReason ??
            'La localizacion no contiene una ruta de BD valida.',
      );
    }

    final path = location.resolvedPath!;
    final file = File(path);
    try {
      if (!await file.exists()) {
        return _failure(
          status: CommercialDatabaseValidationStatus.notFound,
          expectedFileName: location.expectedFileName,
          path: path,
          failureReason: 'El archivo localizado ya no existe.',
        );
      }

      if (!await _hasSqliteHeader(file)) {
        return _failure(
          status: CommercialDatabaseValidationStatus.invalidSqlite,
          expectedFileName: location.expectedFileName,
          path: path,
          failureReason: 'El archivo no tiene encabezado SQLite valido.',
        );
      }
    } on FileSystemException catch (error) {
      return _failure(
        status: CommercialDatabaseValidationStatus.accessError,
        expectedFileName: location.expectedFileName,
        path: path,
        failureReason: error.message,
      );
    }

    Database? db;
    try {
      db = await openDatabase(path, readOnly: true, singleInstance: false);

      final integrityCheckResult = await _readIntegrityCheck(db);
      if (integrityCheckResult.toLowerCase() != 'ok') {
        return _failure(
          status: CommercialDatabaseValidationStatus.integrityFailure,
          expectedFileName: location.expectedFileName,
          path: path,
          isValidSqlite: true,
          integrityCheckResult: integrityCheckResult,
          failureReason:
              'La comprobacion de integridad fallo: $integrityCheckResult.',
        );
      }

      final tables = await _readTables(db);
      final fundamentalDetected = _intersection(
        tables,
        fundamentalOperationalTables,
      );
      final auxiliaryDetected = _intersection(
        tables,
        auxiliaryOperationalTables,
      );
      final missingFundamental = _missing(tables, fundamentalOperationalTables);

      if (missingFundamental.isNotEmpty) {
        return CommercialDatabaseValidationResult.failure(
          status: CommercialDatabaseValidationStatus.notOperationalDatabase,
          expectedFileName: location.expectedFileName,
          path: path,
          isValidSqlite: true,
          integrityCheckResult: integrityCheckResult,
          detectedTables: tables,
          fundamentalTablesDetected: fundamentalDetected,
          auxiliaryTablesDetected: auxiliaryDetected,
          missingFundamentalTables: missingFundamental,
          failureReason:
              'La base SQLite no contiene las senales fundamentales de una BD operacional FROID.',
        );
      }

      return CommercialDatabaseValidationResult.valid(
        expectedFileName: location.expectedFileName,
        path: path,
        integrityCheckResult: integrityCheckResult,
        detectedTables: tables,
        fundamentalTablesDetected: fundamentalDetected,
        auxiliaryTablesDetected: auxiliaryDetected,
        missingFundamentalTables: missingFundamental,
      );
    } on DatabaseException catch (error) {
      final status = _statusForDatabaseException(error);
      return _failure(
        status: status,
        expectedFileName: location.expectedFileName,
        path: path,
        failureReason: error.toString(),
      );
    } on FileSystemException catch (error) {
      return _failure(
        status: CommercialDatabaseValidationStatus.accessError,
        expectedFileName: location.expectedFileName,
        path: path,
        failureReason: error.message,
      );
    } finally {
      await db?.close();
    }
  }

  CommercialDatabaseValidationResult _failureFromLocation(
    CommercialDatabaseLocationResult location,
    CommercialDatabaseValidationStatus status,
    String failureReason,
  ) {
    return _failure(
      status: status,
      expectedFileName: location.expectedFileName,
      path: location.resolvedPath,
      failureReason: failureReason,
    );
  }

  CommercialDatabaseValidationResult _failure({
    required CommercialDatabaseValidationStatus status,
    required String expectedFileName,
    required String? path,
    required String failureReason,
    bool isValidSqlite = false,
    String? integrityCheckResult,
    List<String> detectedTables = const [],
    List<String> fundamentalTablesDetected = const [],
    List<String> auxiliaryTablesDetected = const [],
    List<String> missingFundamentalTables = const [],
  }) {
    return CommercialDatabaseValidationResult.failure(
      status: status,
      expectedFileName: expectedFileName,
      path: path,
      isValidSqlite: isValidSqlite,
      integrityCheckResult: integrityCheckResult,
      detectedTables: detectedTables,
      fundamentalTablesDetected: fundamentalTablesDetected,
      auxiliaryTablesDetected: auxiliaryTablesDetected,
      missingFundamentalTables: missingFundamentalTables,
      failureReason: failureReason,
    );
  }

  Future<bool> _hasSqliteHeader(File file) async {
    final raf = await file.open();
    try {
      final bytes = await raf.read(16);
      final header = String.fromCharCodes(bytes.take(15));
      return header == _sqliteHeader;
    } finally {
      await raf.close();
    }
  }

  Future<String> _readIntegrityCheck(Database db) async {
    final rows = await db.rawQuery('PRAGMA integrity_check');
    if (rows.isEmpty) return '';
    return rows.first.values.first?.toString() ?? '';
  }

  Future<List<String>> _readTables(Database db) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables =
        rows
            .map((row) => row['name']?.toString() ?? '')
            .where((name) => name.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return tables;
  }

  List<String> _intersection(List<String> tables, List<String> expected) {
    final tableSet = tables.toSet();
    return expected.where(tableSet.contains).toList(growable: false);
  }

  List<String> _missing(List<String> tables, List<String> expected) {
    final tableSet = tables.toSet();
    return expected
        .where((table) => !tableSet.contains(table))
        .toList(growable: false);
  }

  CommercialDatabaseValidationStatus _statusForDatabaseException(
    DatabaseException error,
  ) {
    final message = error.toString().toLowerCase();
    if (message.contains('permission') ||
        message.contains('access') ||
        message.contains('unable to open database file') ||
        message.contains('readonly')) {
      return CommercialDatabaseValidationStatus.accessError;
    }
    return CommercialDatabaseValidationStatus.invalidSqlite;
  }
}
