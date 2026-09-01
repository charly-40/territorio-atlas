import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:sqflite/sqflite.dart';

import '../services/client_service.dart';
import '../services/commercial_database_locator.dart';
import '../services/commercial_database_validator.dart';
import 'erp_zip_importer.dart';

class FroidAutoImportSummary {
  final int candidates;
  final int validDatabases;
  final int importedDatabases;
  final int inserted;
  final int updated;
  final int ignored;
  final List<String> diagnostics;

  const FroidAutoImportSummary({
    required this.candidates,
    required this.validDatabases,
    required this.importedDatabases,
    required this.inserted,
    required this.updated,
    required this.ignored,
    required this.diagnostics,
  });

  bool get importedAny => importedDatabases > 0;
}

class FroidAutoImporter {
  static const String storageRoot = '/storage/emulated/0/froid';
  static final RegExp _databaseNamePattern = RegExp(
    r'^FROID_([^_]+)_([^_]+)\.db$',
    caseSensitive: false,
  );

  const FroidAutoImporter();

  Future<FroidAutoImportSummary> importAvailableDatabases() async {
    final diagnostics = <String>[];

    if (!Platform.isAndroid) {
      diagnostics.add('Importacion automatica FROID omitida: no es Android.');
      _log(diagnostics.last);
      return _summary(diagnostics: diagnostics);
    }

    final hasPermission = await _hasStoragePermission();
    if (!hasPermission) {
      diagnostics.add(
        'Importacion automatica FROID omitida: permiso de almacenamiento no concedido.',
      );
      _log(diagnostics.last);
      return _summary(diagnostics: diagnostics);
    }

    final directory = Directory(storageRoot);
    final directoryExists = await _directoryExists(directory, diagnostics);
    if (!directoryExists) {
      if (diagnostics.isEmpty) {
        diagnostics.add(
          'Importacion automatica FROID omitida: no existe $storageRoot.',
        );
        _log(diagnostics.last);
      }
      return _summary(diagnostics: diagnostics);
    }

    final candidates = await _findCandidates(directory, diagnostics);
    var validDatabases = 0;
    var importedDatabases = 0;
    var inserted = 0;
    var updated = 0;
    var ignored = 0;

    for (final candidate in candidates) {
      try {
        final location =
            await CommercialDatabaseLocator(storageRoot: storageRoot).locate(
              CommercialDatabaseIdentity(
                mobilePin: candidate.mobilePin,
                routeCode: candidate.routeCode,
              ),
            );

        final validation = await const CommercialDatabaseValidator().validate(
          location,
        );
        if (!validation.isValid) {
          diagnostics.add(
            '${candidate.fileName}: BD invalida (${validation.status.name}) ${validation.failureReason ?? ''}',
          );
          _log(diagnostics.last);
          continue;
        }

        final internalRouteCode = await _readInternalRouteCode(candidate.path);
        if (internalRouteCode == null || internalRouteCode.isEmpty) {
          diagnostics.add(
            '${candidate.fileName}: SYS_PARAMETROS.VTARUT_CODIGO_K no disponible.',
          );
          _log(diagnostics.last);
          continue;
        }

        if (internalRouteCode != candidate.routeCode) {
          diagnostics.add(
            '${candidate.fileName}: ruta interna $internalRouteCode no coincide con archivo ${candidate.routeCode}.',
          );
          _log(diagnostics.last);
          continue;
        }

        validDatabases++;
        final rows = await ErpZipImporter.importZip(candidate.path);
        final importSummary = await ClientService().importClients(rows);
        importedDatabases++;
        inserted += importSummary['inserted'] ?? 0;
        updated += importSummary['updated'] ?? 0;
        ignored += importSummary['ignored'] ?? 0;

        diagnostics.add(
          '${candidate.fileName}: importada. Nuevos=${importSummary['inserted'] ?? 0}, '
          'Actualizados=${importSummary['updated'] ?? 0}, Ignorados=${importSummary['ignored'] ?? 0}.',
        );
        _log(diagnostics.last);
      } catch (error, stack) {
        diagnostics.add('${candidate.fileName}: error $error');
        _log(diagnostics.last);
        debugPrintStack(stackTrace: stack);
      }
    }

    return FroidAutoImportSummary(
      candidates: candidates.length,
      validDatabases: validDatabases,
      importedDatabases: importedDatabases,
      inserted: inserted,
      updated: updated,
      ignored: ignored,
      diagnostics: List<String>.unmodifiable(diagnostics),
    );
  }

  Future<bool> _hasStoragePermission() async {
    try {
      final status = await Permission.manageExternalStorage.status;
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _directoryExists(
    Directory directory,
    List<String> diagnostics,
  ) async {
    try {
      return await directory.exists();
    } on FileSystemException catch (error) {
      diagnostics.add('Importacion automatica FROID omitida: ${error.message}');
      _log(diagnostics.last);
      return false;
    }
  }

  Future<List<_FroidDatabaseCandidate>> _findCandidates(
    Directory directory,
    List<String> diagnostics,
  ) async {
    final candidates = <_FroidDatabaseCandidate>[];

    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final fileName = p.basename(entity.path);
        final match = _databaseNamePattern.firstMatch(fileName);
        if (match == null) continue;

        final mobilePin = match.group(1)?.trim() ?? '';
        final routeCode = match.group(2)?.trim() ?? '';
        if (mobilePin.isEmpty || routeCode.isEmpty) continue;

        candidates.add(
          _FroidDatabaseCandidate(
            path: entity.path,
            fileName: fileName,
            mobilePin: mobilePin,
            routeCode: routeCode,
          ),
        );
      }
    } on FileSystemException catch (error) {
      diagnostics.add(
        'Importacion automatica FROID omitida: no se pudo listar $storageRoot. ${error.message}',
      );
      _log(diagnostics.last);
    }

    candidates.sort((a, b) => a.fileName.compareTo(b.fileName));
    return candidates;
  }

  Future<String?> _readInternalRouteCode(String databasePath) async {
    Database? database;
    try {
      database = await openDatabase(
        databasePath,
        readOnly: true,
        singleInstance: false,
      );

      final rows = await database.query(
        'SYS_PARAMETROS',
        columns: const ['VTARUT_CODIGO_K'],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return rows.first['VTARUT_CODIGO_K']?.toString().trim();
    } finally {
      await database?.close();
    }
  }

  FroidAutoImportSummary _summary({required List<String> diagnostics}) {
    return FroidAutoImportSummary(
      candidates: 0,
      validDatabases: 0,
      importedDatabases: 0,
      inserted: 0,
      updated: 0,
      ignored: 0,
      diagnostics: List<String>.unmodifiable(diagnostics),
    );
  }

  void _log(String message) {
    debugPrint('[FROID_AUTO_IMPORT] $message');
  }
}

class _FroidDatabaseCandidate {
  final String path;
  final String fileName;
  final String mobilePin;
  final String routeCode;

  const _FroidDatabaseCandidate({
    required this.path,
    required this.fileName,
    required this.mobilePin,
    required this.routeCode,
  });
}
