import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_osm/services/client_coordinate_update_service.dart';

class _FakeGateway implements FrogClientCoordinateGateway {
  final bool accepted;
  String? clientCode;
  String? addressCode;

  _FakeGateway(this.accepted);

  @override
  Future<bool> submit({
    required String clientCode,
    required String addressCode,
    required double latitude,
    required double longitude,
  }) async {
    this.clientCode = clientCode;
    this.addressCode = addressCode;
    return accepted;
  }
}

void main() {
  late Database db;
  late ClientCoordinateUpdateService service;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    db = await openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE clients (
        id INTEGER PRIMARY KEY,
        external_id TEXT,
        external_branch_id TEXT,
        route INTEGER,
        frequency INTEGER,
        lat REAL,
        lng REAL,
        business_name TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE pending_client_coordinates (
        client_id INTEGER PRIMARY KEY,
        external_id TEXT NOT NULL,
        external_branch_id TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        status TEXT NOT NULL,
        captured_at TEXT NOT NULL,
        confirmed_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE change_log (
        client_id INTEGER,
        route INTEGER,
        frequency INTEGER,
        change_type TEXT,
        old_value TEXT,
        new_value TEXT,
        created_at TEXT,
        sent_at TEXT
      )
    ''');
    await db.insert('clients', {
      'id': 7,
      'external_id': 'CLI-22',
      'external_branch_id': 'DIR-3',
      'route': 4,
      'frequency': 2,
      'lat': 19.0,
      'lng': -99.0,
      'business_name': 'Negocio conservado',
    });
    service = ClientCoordinateUpdateService(databaseProvider: () async => db);
  });

  tearDown(() async => db.close());

  test('valida coordenadas finitas dentro de rango y no (0,0)', () {
    expect(ClientCoordinateUpdateService.isValid(19.4, -99.1), isTrue);
    expect(ClientCoordinateUpdateService.isValid(91, -99), isFalse);
    expect(ClientCoordinateUpdateService.isValid(19, 181), isFalse);
    expect(ClientCoordinateUpdateService.isValid(double.nan, -99), isFalse);
    expect(ClientCoordinateUpdateService.isValid(0, 0), isFalse);
  });

  test(
    'guarda coordenadas e identidad, deja estado pendiente y conserva negocio',
    () async {
      await service.savePendingCoordinates(
        clientId: 7,
        latitude: 19.4326,
        longitude: -99.1332,
      );

      final client = (await db.query('clients')).single;
      final pending = (await db.query('pending_client_coordinates')).single;
      expect(client['lat'], 19.4326);
      expect(client['lng'], -99.1332);
      expect(client['business_name'], 'Negocio conservado');
      expect(pending['external_id'], 'CLI-22');
      expect(pending['external_branch_id'], 'DIR-3');
      expect(pending['status'], 'pending');
      expect(await service.hasPendingCoordinates(7), isTrue);
    },
  );

  test('rechaza coordenadas inválidas sin guardar cambios', () async {
    await expectLater(
      service.savePendingCoordinates(clientId: 7, latitude: 91, longitude: -99),
      throwsA(isA<ClientCoordinateException>()),
    );
    expect((await db.query('pending_client_coordinates')), isEmpty);
    expect((await db.query('clients')).single['lat'], 19.0);
  });

  test('rechaza cliente sin identidad de domicilio', () async {
    await db.update('clients', {'external_branch_id': null}, where: 'id = 7');
    await expectLater(
      service.savePendingCoordinates(
        clientId: 7,
        latitude: 19.4,
        longitude: -99.1,
      ),
      throwsA(isA<ClientCoordinateException>()),
    );
    expect((await db.query('pending_client_coordinates')), isEmpty);
  });

  test('solo marca confirmado ante aceptación explícita del gateway', () async {
    await service.savePendingCoordinates(
      clientId: 7,
      latitude: 19.4,
      longitude: -99.1,
    );
    final rejected = _FakeGateway(false);
    expect(await service.submitPending(7, rejected), isFalse);
    expect(
      (await db.query('pending_client_coordinates')).single['status'],
      'pending',
    );

    final accepted = _FakeGateway(true);
    expect(await service.submitPending(7, accepted), isTrue);
    expect(accepted.clientCode, 'CLI-22');
    expect(accepted.addressCode, 'DIR-3');
    final row = (await db.query('pending_client_coordinates')).single;
    expect(row['status'], 'confirmed');
    expect(row['confirmed_at'], isNotNull);
  });

  test(
    'actualiza una sola fila FROID por cliente y domicilio oficiales',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'ta-froid-coordinate-',
      );
      final froidDb = await openDatabase('${directory.path}/FROID_test.db');
      addTearDown(() async {
        await froidDb.close();
        await directory.delete(recursive: true);
      });
      await froidDb.execute('''
      CREATE TABLE CTE_CLIENTE (
        CTECLI_CODIGO_K TEXT,
        CTEDIR_CODIGO_K TEXT,
        MAP_X REAL,
        MAP_Y REAL,
        ACTUALIZADO INTEGER,
        NOMBRE_COMERCIAL TEXT
      )
    ''');
      await froidDb.insert('CTE_CLIENTE', {
        'CTECLI_CODIGO_K': 'CLI-A',
        'CTEDIR_CODIGO_K': 'DIR-1',
        'MAP_X': -98.0,
        'MAP_Y': 18.0,
        'ACTUALIZADO': 0,
        'NOMBRE_COMERCIAL': 'Conservar este negocio',
      });
      await froidDb.insert('CTE_CLIENTE', {
        'CTECLI_CODIGO_K': 'CLI-A',
        'CTEDIR_CODIGO_K': 'DIR-2',
        'MAP_X': -97.0,
        'MAP_Y': 17.0,
        'ACTUALIZADO': 0,
        'NOMBRE_COMERCIAL': 'Otro domicilio',
      });
      await froidDb.insert('CTE_CLIENTE', {
        'CTECLI_CODIGO_K': 'CLI-B',
        'CTEDIR_CODIGO_K': 'DIR-1',
        'MAP_X': -96.0,
        'MAP_Y': 16.0,
        'ACTUALIZADO': 0,
        'NOMBRE_COMERCIAL': 'Otro cliente',
      });

      await service.updateFroidCoordinates(
        databasePath: '${directory.path}/FROID_test.db',
        clientCode: 'CLI-A',
        addressCode: 'DIR-1',
        latitude: 19.4326,
        longitude: -99.1332,
      );

      final rows = await froidDb.query(
        'CTE_CLIENTE',
        orderBy: 'CTECLI_CODIGO_K, CTEDIR_CODIGO_K',
      );
      expect(rows[0]['MAP_X'], -99.1332);
      expect(rows[0]['MAP_Y'], 19.4326);
      expect(rows[0]['ACTUALIZADO'], 1);
      expect(rows[0]['NOMBRE_COMERCIAL'], 'Conservar este negocio');
      expect(rows[1]['MAP_X'], -97.0);
      expect(rows[1]['MAP_Y'], 17.0);
      expect(rows[1]['ACTUALIZADO'], 0);
      expect(rows[2]['MAP_X'], -96.0);
      expect(rows[2]['MAP_Y'], 16.0);
      expect(rows[2]['ACTUALIZADO'], 0);
    },
  );

  test('revierte FROID si la identidad coincide con más de una fila', () async {
    final directory = await Directory.systemTemp.createTemp(
      'ta-froid-duplicate-',
    );
    final froidDb = await openDatabase('${directory.path}/FROID_test.db');
    addTearDown(() async {
      await froidDb.close();
      await directory.delete(recursive: true);
    });
    await froidDb.execute('''
      CREATE TABLE CTE_CLIENTE (
        CTECLI_CODIGO_K TEXT,
        CTEDIR_CODIGO_K TEXT,
        MAP_X REAL,
        MAP_Y REAL,
        ACTUALIZADO INTEGER
      )
    ''');
    for (var i = 0; i < 2; i++) {
      await froidDb.insert('CTE_CLIENTE', {
        'CTECLI_CODIGO_K': 'CLI-DUP',
        'CTEDIR_CODIGO_K': 'DIR-DUP',
        'MAP_X': -98.0,
        'MAP_Y': 18.0,
        'ACTUALIZADO': 0,
      });
    }

    await expectLater(
      service.updateFroidCoordinates(
        databasePath: '${directory.path}/FROID_test.db',
        clientCode: 'CLI-DUP',
        addressCode: 'DIR-DUP',
        latitude: 19,
        longitude: -99,
      ),
      throwsA(isA<ClientCoordinateException>()),
    );
    final unchanged = await froidDb.query('CTE_CLIENTE');
    expect(unchanged, hasLength(2));
    expect(unchanged.every((row) => row['MAP_X'] == -98.0), isTrue);
    expect(unchanged.every((row) => row['ACTUALIZADO'] == 0), isTrue);
  });

  test('falla sin modificar FROID si no existe la identidad exacta', () async {
    final directory = await Directory.systemTemp.createTemp(
      'ta-froid-missing-',
    );
    final froidDb = await openDatabase('${directory.path}/FROID_test.db');
    addTearDown(() async {
      await froidDb.close();
      await directory.delete(recursive: true);
    });
    await froidDb.execute('''
      CREATE TABLE CTE_CLIENTE (
        CTECLI_CODIGO_K TEXT,
        CTEDIR_CODIGO_K TEXT,
        MAP_X REAL,
        MAP_Y REAL,
        ACTUALIZADO INTEGER
      )
    ''');
    await froidDb.insert('CTE_CLIENTE', {
      'CTECLI_CODIGO_K': 'CLI-A',
      'CTEDIR_CODIGO_K': 'DIR-OTHER',
      'MAP_X': -98.0,
      'MAP_Y': 18.0,
      'ACTUALIZADO': 0,
    });

    await expectLater(
      service.updateFroidCoordinates(
        databasePath: '${directory.path}/FROID_test.db',
        clientCode: 'CLI-A',
        addressCode: 'DIR-EXPECTED',
        latitude: 19,
        longitude: -99,
      ),
      throwsA(isA<ClientCoordinateException>()),
    );
    final row = (await froidDb.query('CTE_CLIENTE')).single;
    expect(row['MAP_X'], -98.0);
    expect(row['MAP_Y'], 18.0);
    expect(row['ACTUALIZADO'], 0);
  });
}
