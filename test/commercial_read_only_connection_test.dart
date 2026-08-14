import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_osm/services/commercial_database_validator.dart';
import 'package:tracker_osm/services/commercial_read_only_connection.dart';

void main() {
  group('CommercialReadOnlyConnection', () {
    late Directory tempRoot;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('froid_read_only_test_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('no abre una BD con resultado de validacion invalido', () async {
      final invalidValidation = CommercialDatabaseValidationResult.failure(
        status: CommercialDatabaseValidationStatus.notOperationalDatabase,
        expectedFileName: 'FROID_40640201_40640201.db',
        path: p.join(tempRoot.path, 'FROID_40640201_40640201.db'),
        isValidSqlite: true,
        integrityCheckResult: 'ok',
        detectedTables: const [],
        fundamentalTablesDetected: const [],
        auxiliaryTablesDetected: const [],
        missingFundamentalTables:
            CommercialDatabaseValidator.fundamentalOperationalTables,
        failureReason: 'No es una BD operacional FROID.',
      );

      await expectLater(
        CommercialReadOnlyConnection.open(invalidValidation),
        throwsA(isA<CommercialReadOnlyConnectionException>()),
      );
    });

    test('abre una BD valida en modo read-only y permite SELECT', () async {
      final validation = await _createValidatedDatabase(tempRoot.path);
      final connection = await CommercialReadOnlyConnection.open(validation);

      try {
        expect(connection.isOpen, isTrue);

        final rows = await connection.select(
          'SELECT ID, NAME FROM CTE_CLIENTE WHERE ID = ?',
          [1],
        );

        expect(rows, hasLength(1));
        expect(rows.first['NAME'], 'CLIENTE 1');
      } finally {
        await connection.close();
      }
    });

    test(
      'cierra correctamente y no permite consultas despues de cerrar',
      () async {
        final validation = await _createValidatedDatabase(tempRoot.path);
        final connection = await CommercialReadOnlyConnection.open(validation);

        await connection.close();

        expect(connection.isOpen, isFalse);
        await expectLater(
          connection.select('SELECT 1'),
          throwsA(isA<CommercialReadOnlyConnectionException>()),
        );
      },
    );

    test(
      'no expone operaciones de escritura y rechaza SQL no SELECT',
      () async {
        final validation = await _createValidatedDatabase(tempRoot.path);
        final connection = await CommercialReadOnlyConnection.open(validation);

        try {
          await expectLater(
            connection.select(
              'INSERT INTO CTE_CLIENTE (ID, NAME) VALUES (2, "CLIENTE 2")',
            ),
            throwsA(isA<CommercialReadOnlyConnectionException>()),
          );

          final rows = await connection.select(
            'SELECT COUNT(*) AS total FROM CTE_CLIENTE',
          );
          expect(rows.first['total'], 1);
        } finally {
          await connection.close();
        }
      },
    );
  });
}

Future<CommercialDatabaseValidationResult> _createValidatedDatabase(
  String storageRoot,
) async {
  final path = p.join(storageRoot, 'FROID_40640201_40640201.db');
  final db = await openDatabase(path, singleInstance: false);
  try {
    for (final table
        in CommercialDatabaseValidator.fundamentalOperationalTables) {
      final columns = table == 'CTE_CLIENTE'
          ? 'ID INTEGER, NAME TEXT'
          : 'ID INTEGER';
      await db.execute('CREATE TABLE $table ($columns)');
    }
    await db.insert('CTE_CLIENTE', {'ID': 1, 'NAME': 'CLIENTE 1'});
  } finally {
    await db.close();
  }

  return CommercialDatabaseValidationResult.valid(
    expectedFileName: 'FROID_40640201_40640201.db',
    path: path,
    integrityCheckResult: 'ok',
    detectedTables: CommercialDatabaseValidator.fundamentalOperationalTables,
    fundamentalTablesDetected:
        CommercialDatabaseValidator.fundamentalOperationalTables,
    auxiliaryTablesDetected: const [],
    missingFundamentalTables: const [],
  );
}
