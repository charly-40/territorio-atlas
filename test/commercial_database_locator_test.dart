import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tracker_osm/services/commercial_database_locator.dart';

void main() {
  group('CommercialDatabaseLocator', () {
    late Directory tempRoot;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('froid_locator_test_');
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('genera el nombre FROID esperado por mobilePin y ruta', () {
      final fileName = CommercialDatabaseLocator.buildExpectedFileName(
        mobilePin: '40640201',
        routeCode: '40640201',
      );

      expect(fileName, 'FROID_40640201_40640201.db');
      expect(fileName.endsWith('.db'), isTrue);
    });

    test('devuelve encontrado cuando existe la base esperada', () async {
      final expectedPath = p.join(tempRoot.path, 'FROID_40640201_40640201.db');
      await File(expectedPath).writeAsString('');

      final locator = CommercialDatabaseLocator(storageRoot: tempRoot.path);
      final result = await locator.locate(
        const CommercialDatabaseIdentity(
          mobilePin: '40640201',
          routeCode: '40640201',
        ),
      );

      expect(result.status, CommercialDatabaseLocationStatus.found);
      expect(result.isFound, isTrue);
      expect(result.expectedFileName, 'FROID_40640201_40640201.db');
      expect(result.resolvedPath, expectedPath);
    });

    test('devuelve no encontrado cuando falta la base esperada', () async {
      final locator = CommercialDatabaseLocator(storageRoot: tempRoot.path);
      final result = await locator.locate(
        const CommercialDatabaseIdentity(
          mobilePin: '40640201',
          routeCode: '40640201',
        ),
      );

      expect(result.status, CommercialDatabaseLocationStatus.notFound);
      expect(result.isFound, isFalse);
      expect(result.expectedFileName, 'FROID_40640201_40640201.db');
      expect(
        result.resolvedPath,
        p.join(tempRoot.path, 'FROID_40640201_40640201.db'),
      );
    });

    test('devuelve entrada invalida cuando mobilePin esta vacio', () async {
      final locator = CommercialDatabaseLocator(storageRoot: tempRoot.path);
      final result = await locator.locate(
        const CommercialDatabaseIdentity(mobilePin: '', routeCode: '40640201'),
      );

      expect(result.status, CommercialDatabaseLocationStatus.invalidInput);
      expect(result.failureReason, 'El mobilePin no puede estar vacio.');
    });

    test('devuelve entrada invalida cuando ruta esta vacia', () async {
      final locator = CommercialDatabaseLocator(storageRoot: tempRoot.path);
      final result = await locator.locate(
        const CommercialDatabaseIdentity(mobilePin: '40640201', routeCode: ''),
      );

      expect(result.status, CommercialDatabaseLocationStatus.invalidInput);
      expect(result.failureReason, 'El codigo de ruta no puede estar vacio.');
    });

    test(
      'devuelve almacenamiento no disponible cuando la raiz no existe',
      () async {
        final missingRoot = p.join(tempRoot.path, 'missing_froid_root');
        final locator = CommercialDatabaseLocator(storageRoot: missingRoot);
        final result = await locator.locate(
          const CommercialDatabaseIdentity(
            mobilePin: '40640201',
            routeCode: '40640201',
          ),
        );

        expect(
          result.status,
          CommercialDatabaseLocationStatus.storageUnavailable,
        );
        expect(result.storageRoot, missingRoot);
        expect(
          result.failureReason,
          'La raiz de almacenamiento FROID no existe.',
        );
      },
    );
  });
}
