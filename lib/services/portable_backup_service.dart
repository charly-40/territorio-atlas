import 'dart:io';

import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../db/database_helper.dart';

class BackupValidationException implements Exception {
  final String message;

  const BackupValidationException(this.message);

  @override
  String toString() => message;
}

class BackupValidationResult {
  final String path;
  final int schemaVersion;
  final int fileSizeBytes;
  final List<String> tables;
  final List<String> missingTables;
  final String integrityResult;

  const BackupValidationResult({
    required this.path,
    required this.schemaVersion,
    required this.fileSizeBytes,
    required this.tables,
    required this.missingTables,
    required this.integrityResult,
  });

  bool get requiresUpgrade {
    return schemaVersion < DatabaseHelper.currentSchemaVersion;
  }
}

class PortableBackupFile {
  final File file;
  final String suggestedName;
  final DateTime createdAt;
  final BackupValidationResult validation;

  const PortableBackupFile({
    required this.file,
    required this.suggestedName,
    required this.createdAt,
    required this.validation,
  });
}

class PortableBackupService {
  static const _sqliteHeader = 'SQLite format 3';

  Future<PortableBackupFile> createTemporaryBackup() async {
    final tempDir = await getTemporaryDirectory();
    final createdAt = DateTime.now();
    final suggestedName = _backupFileName(createdAt);
    final tempFile = File(
      join(
        tempDir.path,
        'territorio_atlas_backup_${createdAt.microsecondsSinceEpoch}.db',
      ),
    );

    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    try {
      final db = await DatabaseHelper.instance.database;
      await db.execute('VACUUM INTO ${_sqlLiteral(tempFile.path)}');

      final validation = await validateBackupFile(
        tempFile,
        requireCurrentSchemaTables: true,
      );

      return PortableBackupFile(
        file: tempFile,
        suggestedName: suggestedName,
        createdAt: createdAt,
        validation: validation,
      );
    } catch (_) {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      rethrow;
    }
  }

  Future<BackupValidationResult> validateBackupFile(
    File file, {
    bool requireCurrentSchemaTables = false,
  }) async {
    if (!await file.exists()) {
      throw const BackupValidationException(
        'El archivo no existe o no es accesible.',
      );
    }

    final size = await file.length();
    if (size < 100) {
      throw const BackupValidationException(
        'El archivo no parece ser una base SQLite valida.',
      );
    }

    await _verifySqliteHeader(file);

    Database? db;
    try {
      db = await openDatabase(file.path, readOnly: true, singleInstance: false);

      final integrity = await db.rawQuery('PRAGMA integrity_check');
      final integrityResult = integrity.isEmpty
          ? ''
          : integrity.first.values.first?.toString() ?? '';
      if (integrityResult.toLowerCase() != 'ok') {
        throw BackupValidationException(
          'La comprobacion de integridad fallo: $integrityResult',
        );
      }

      final version = await _readUserVersion(db);
      if (version > DatabaseHelper.currentSchemaVersion) {
        throw BackupValidationException(
          'Este respaldo requiere una version mas nueva de Territorio Atlas.',
        );
      }

      final tables = await _readTables(db);
      final expectedTables = requireCurrentSchemaTables
          ? DatabaseHelper.currentCriticalTables
          : _expectedTablesForVersion(version);
      final missingTables = expectedTables
          .where((table) => !tables.contains(table))
          .toList(growable: false);

      if (missingTables.isNotEmpty) {
        throw BackupValidationException(
          'El respaldo no contiene tablas criticas: ${missingTables.join(', ')}.',
        );
      }

      return BackupValidationResult(
        path: file.path,
        schemaVersion: version,
        fileSizeBytes: size,
        tables: tables.toList(growable: false),
        missingTables: missingTables,
        integrityResult: integrityResult,
      );
    } finally {
      await db?.close();
    }
  }

  Future<BackupValidationResult> validateCurrentOpenDatabase(
    Database db,
  ) async {
    final integrity = await db.rawQuery('PRAGMA integrity_check');
    final integrityResult = integrity.isEmpty
        ? ''
        : integrity.first.values.first?.toString() ?? '';
    if (integrityResult.toLowerCase() != 'ok') {
      throw BackupValidationException(
        'La base restaurada no paso integridad: $integrityResult',
      );
    }

    final version = await _readUserVersion(db);
    if (version > DatabaseHelper.currentSchemaVersion) {
      throw BackupValidationException(
        'La base restaurada requiere una version mas nueva de Territorio Atlas.',
      );
    }

    final tables = await _readTables(db);
    final missingTables = DatabaseHelper.currentCriticalTables
        .where((table) => !tables.contains(table))
        .toList(growable: false);
    if (missingTables.isNotEmpty) {
      throw BackupValidationException(
        'La base restaurada no contiene tablas criticas: ${missingTables.join(', ')}.',
      );
    }

    final path = join(await getDatabasesPath(), 'atlas.db');
    final file = File(path);
    return BackupValidationResult(
      path: path,
      schemaVersion: version,
      fileSizeBytes: await file.length(),
      tables: tables.toList(growable: false),
      missingTables: missingTables,
      integrityResult: integrityResult,
    );
  }

  Future<void> restoreValidatedBackup(File backupFile) async {
    await validateBackupFile(backupFile);

    final dbPath = await getDatabasesPath();
    final atlasPath = join(dbPath, 'atlas.db');
    final atlasFile = File(atlasPath);
    final protectionFile = File(
      join(
        (await getTemporaryDirectory()).path,
        'atlas_before_restore_${DateTime.now().microsecondsSinceEpoch}.db',
      ),
    );

    var protectionCreated = false;

    try {
      if (await atlasFile.exists()) {
        final currentBackup = await createTemporaryBackup();
        await currentBackup.file.copy(protectionFile.path);
        protectionCreated = true;
        await currentBackup.file.delete();
      }

      await DatabaseHelper.instance.resetDatabase();
      await _deleteDatabaseFiles(atlasPath);
      await backupFile.copy(atlasPath);

      final restoredDb = await DatabaseHelper.instance.database;
      await validateCurrentOpenDatabase(restoredDb);

      if (protectionCreated && await protectionFile.exists()) {
        await protectionFile.delete();
      }
    } catch (_) {
      await DatabaseHelper.instance.resetDatabase();
      await _deleteDatabaseFiles(atlasPath);

      if (protectionCreated && await protectionFile.exists()) {
        await protectionFile.copy(atlasPath);
        await protectionFile.delete();
        final restoredPrevious = await DatabaseHelper.instance.database;
        await validateCurrentOpenDatabase(restoredPrevious);
      }

      rethrow;
    }
  }

  Future<void> _verifySqliteHeader(File file) async {
    final raf = await file.open();
    try {
      final bytes = await raf.read(16);
      final header = String.fromCharCodes(bytes.take(15));
      if (header != _sqliteHeader) {
        throw const BackupValidationException(
          'El archivo seleccionado no es una base SQLite valida.',
        );
      }
    } finally {
      await raf.close();
    }
  }

  Future<int> _readUserVersion(Database db) async {
    final rows = await db.rawQuery('PRAGMA user_version');
    if (rows.isEmpty) return 0;
    return (rows.first['user_version'] as int?) ?? 0;
  }

  Future<Set<String>> _readTables(Database db) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    return rows
        .map((row) => row['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toSet();
  }

  List<String> _expectedTablesForVersion(int version) {
    final tables = <String>['clients', 'sessions', 'points'];
    if (version >= 5) tables.add('session_visits');
    if (version >= 6) tables.add('daily_route_tracking');
    if (version >= 8) tables.add('change_log');
    if (version >= 9) tables.add('sales_history');
    if (version >= 11) tables.add('daily_sales_cache');
    if (version >= 19) tables.add('phone_directory');
    if (version >= 20) tables.add('ta_client_observations');
    if (version >= 21) tables.add('ta_order_delivery_observations');
    return tables;
  }

  Future<void> _deleteDatabaseFiles(String atlasPath) async {
    for (final path in [atlasPath, '$atlasPath-wal', '$atlasPath-shm']) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  String _backupFileName(DateTime date) {
    return 'TerritorioAtlas_Backup_'
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}_'
        '${date.hour.toString().padLeft(2, '0')}-'
        '${date.minute.toString().padLeft(2, '0')}.db';
  }

  String _sqlLiteral(String value) {
    return "'${value.replaceAll("'", "''")}'";
  }
}
