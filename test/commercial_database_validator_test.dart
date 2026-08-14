import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_osm/services/commercial_database_locator.dart';
import 'package:tracker_osm/services/commercial_database_validator.dart';

void main() {
  group('CommercialDatabaseValidator', () {
    late Directory tempRoot;
    late CommercialDatabaseValidator validator;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('froid_validator_test_');
      validator = const CommercialDatabaseValidator();
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('devuelve notFound cuando el locator no encontro archivo', () async {
      final location = CommercialDatabaseLocationResult.notFound(
        expectedFileName: 'FROID_40640201_40640201.db',
        resolvedPath: p.join(tempRoot.path, 'FROID_40640201_40640201.db'),
        storageRoot: tempRoot.path,
      );

      final result = await validator.validate(location);

      expect(result.status, CommercialDatabaseValidationStatus.notFound);
      expect(result.isValidSqlite, isFalse);
    });

    test(
      'devuelve notFound cuando el archivo ya no existe fisicamente',
      () async {
        final location = _foundLocation(tempRoot.path);

        final result = await validator.validate(location);

        expect(result.status, CommercialDatabaseValidationStatus.notFound);
        expect(result.failureReason, 'El archivo localizado ya no existe.');
      },
    );

    test('devuelve invalidSqlite cuando el archivo no es SQLite', () async {
      final path = p.join(tempRoot.path, 'FROID_40640201_40640201.db');
      await File(path).writeAsString('no soy una base sqlite');

      final result = await validator.validate(_foundLocation(tempRoot.path));

      expect(result.status, CommercialDatabaseValidationStatus.invalidSqlite);
      expect(result.isValidSqlite, isFalse);
    });

    test(
      'devuelve accessError cuando el locator no tiene ruta usable',
      () async {
        final location = CommercialDatabaseLocationResult.storageUnavailable(
          expectedFileName: 'FROID_40640201_40640201.db',
          storageRoot: '',
          failureReason: 'La raiz de almacenamiento FROID no esta configurada.',
        );

        final result = await validator.validate(location);

        expect(result.status, CommercialDatabaseValidationStatus.accessError);
        expect(result.path, isNull);
        expect(
          result.failureReason,
          'La raiz de almacenamiento FROID no esta configurada.',
        );
      },
    );

    test(
      'devuelve notOperationalDatabase para SQLite sin tablas FROID',
      () async {
        final path = p.join(tempRoot.path, 'FROID_40640201_40640201.db');
        final db = await openDatabase(path, singleInstance: false);
        try {
          await db.execute('CREATE TABLE GENERICA (ID INTEGER)');
        } finally {
          await db.close();
        }

        final result = await validator.validate(_foundLocation(tempRoot.path));

        expect(
          result.status,
          CommercialDatabaseValidationStatus.notOperationalDatabase,
        );
        expect(result.isValidSqlite, isTrue);
        expect(result.integrityCheckResult, 'ok');
        expect(result.detectedTables, contains('GENERICA'));
        expect(
          result.missingFundamentalTables,
          CommercialDatabaseValidator.fundamentalOperationalTables,
        );
      },
    );

    test('devuelve valid para SQLite operacional FROID reconocible', () async {
      final path = p.join(tempRoot.path, 'FROID_40640201_40640201.db');
      final db = await openDatabase(path, singleInstance: false);
      try {
        for (final table
            in CommercialDatabaseValidator.fundamentalOperationalTables) {
          await db.execute('CREATE TABLE $table (ID INTEGER)');
        }
        await db.execute('CREATE TABLE PED_CLIENTEENC (ID INTEGER)');
        await db.execute('CREATE TABLE SYS_VISITA (ID INTEGER)');
      } finally {
        await db.close();
      }

      final result = await validator.validate(_foundLocation(tempRoot.path));

      expect(result.status, CommercialDatabaseValidationStatus.valid);
      expect(result.isValid, isTrue);
      expect(result.isValidSqlite, isTrue);
      expect(result.integrityCheckResult, 'ok');
      expect(
        result.fundamentalTablesDetected,
        CommercialDatabaseValidator.fundamentalOperationalTables,
      );
      expect(result.auxiliaryTablesDetected, contains('PED_CLIENTEENC'));
      expect(result.auxiliaryTablesDetected, contains('SYS_VISITA'));
      expect(result.missingFundamentalTables, isEmpty);
    });
  });
}

CommercialDatabaseLocationResult _foundLocation(String storageRoot) {
  return CommercialDatabaseLocationResult.found(
    expectedFileName: 'FROID_40640201_40640201.db',
    resolvedPath: p.join(storageRoot, 'FROID_40640201_40640201.db'),
    storageRoot: storageRoot,
  );
}
