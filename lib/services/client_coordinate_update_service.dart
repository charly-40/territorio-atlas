import 'package:geolocator/geolocator.dart';
import 'package:sqflite/sqflite.dart';

import '../db/database_helper.dart';
import 'commercial_database_locator.dart';
import 'commercial_database_validator.dart';

class ClientCoordinateException implements Exception {
  final String message;

  const ClientCoordinateException(this.message);

  @override
  String toString() => message;
}

/// Boundary for a future FROG-compatible sender. A gateway must return true
/// only when the central system has explicitly accepted the update.
abstract interface class FrogClientCoordinateGateway {
  Future<bool> submit({
    required String clientCode,
    required String addressCode,
    required double latitude,
    required double longitude,
  });
}

class ClientCoordinateUpdateService {
  final DatabaseHelper _databaseHelper;
  final Future<Database> Function()? _databaseProvider;

  ClientCoordinateUpdateService({
    DatabaseHelper? databaseHelper,
    Future<Database> Function()? databaseProvider,
  }) : _databaseHelper = databaseHelper ?? DatabaseHelper.instance,
       _databaseProvider = databaseProvider;

  Future<Database> get _database =>
      _databaseProvider?.call() ?? _databaseHelper.database;

  Future<String> updateFroidCoordinatesForRoute({
    required String routeCode,
    required String clientCode,
    required String addressCode,
    required double latitude,
    required double longitude,
  }) async {
    final route = routeCode.trim();
    final client = clientCode.trim();
    final address = addressCode.trim();
    if (route.isEmpty || client.isEmpty || address.isEmpty) {
      throw const ClientCoordinateException(
        'Se requieren ruta, código oficial de cliente y código de domicilio.',
      );
    }
    if (!isValid(latitude, longitude)) {
      throw const ClientCoordinateException(
        'Las coordenadas GPS no son válidas.',
      );
    }

    final failures = <String>[];
    for (final storageRoot in CommercialDatabaseLocator.standardStorageRoots) {
      final location = await CommercialDatabaseLocator(
        storageRoot: storageRoot,
      ).locate(CommercialDatabaseIdentity(mobilePin: route, routeCode: route));
      if (!location.isFound) continue;

      final validation = await const CommercialDatabaseValidator().validate(
        location,
      );
      if (!validation.isValid) {
        failures.add('${location.resolvedPath}: ${validation.status.name}');
        continue;
      }

      final path = location.resolvedPath!;
      final routeMatches = await _databaseHasRoute(path, route);
      if (!routeMatches) {
        failures.add('$path: SYS_PARAMETROS no coincide con ruta $route');
        continue;
      }

      await updateFroidCoordinates(
        databasePath: path,
        clientCode: client,
        addressCode: address,
        latitude: latitude,
        longitude: longitude,
      );
      return path;
    }

    final details = failures.isEmpty ? '' : ' ${failures.join('; ')}';
    throw ClientCoordinateException(
      'No se encontró una base FROID válida para la ruta $route en '
      '${CommercialDatabaseLocator.standardStorageRoots.join(', ')}.$details',
    );
  }

  Future<void> updateFroidCoordinates({
    required String databasePath,
    required String clientCode,
    required String addressCode,
    required double latitude,
    required double longitude,
  }) async {
    final client = clientCode.trim();
    final address = addressCode.trim();
    if (client.isEmpty || address.isEmpty) {
      throw const ClientCoordinateException(
        'Los códigos oficiales de cliente y domicilio son obligatorios.',
      );
    }
    if (!isValid(latitude, longitude)) {
      throw const ClientCoordinateException(
        'Las coordenadas GPS no son válidas.',
      );
    }

    Database? db;
    try {
      db = await openDatabase(
        databasePath,
        readOnly: false,
        singleInstance: false,
      );
      await db.transaction((txn) async {
        final affected = await txn.rawUpdate(
          '''
          UPDATE CTE_CLIENTE
          SET MAP_X = ?, MAP_Y = ?, ACTUALIZADO = 1
          WHERE CTECLI_CODIGO_K = ?
            AND CTEDIR_CODIGO_K = ?
          ''',
          [longitude, latitude, client, address],
        );
        if (affected != 1) {
          throw ClientCoordinateException(
            'La actualización de CTE_CLIENTE afectó $affected filas; se requiere exactamente una.',
          );
        }
      });
    } on ClientCoordinateException {
      rethrow;
    } catch (error) {
      throw ClientCoordinateException(
        'No se pudo actualizar la base FROID ($databasePath): $error',
      );
    } finally {
      await db?.close();
    }
  }

  Future<bool> _databaseHasRoute(String path, String expectedRoute) async {
    Database? db;
    try {
      db = await openDatabase(path, readOnly: true, singleInstance: false);
      final rows = await db.query(
        'SYS_PARAMETROS',
        columns: const ['VTARUT_CODIGO_K'],
        limit: 1,
      );
      return rows.isNotEmpty &&
          rows.first['VTARUT_CODIGO_K']?.toString().trim() == expectedRoute;
    } catch (_) {
      return false;
    } finally {
      await db?.close();
    }
  }

  static bool isValid(double latitude, double longitude) =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      !(latitude == 0 && longitude == 0);

  Future<Position> captureCurrentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ClientCoordinateException('Activa el servicio de ubicación.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const ClientCoordinateException(
        'No se concedió permiso de ubicación.',
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const ClientCoordinateException(
        'El permiso de ubicación está bloqueado en ajustes.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
    if (!isValid(position.latitude, position.longitude)) {
      throw const ClientCoordinateException(
        'El GPS devolvió coordenadas inválidas.',
      );
    }
    return position;
  }

  Future<void> savePendingCoordinates({
    required int clientId,
    required double latitude,
    required double longitude,
  }) async {
    if (!isValid(latitude, longitude)) {
      throw const ClientCoordinateException(
        'Las coordenadas GPS no son válidas.',
      );
    }

    final db = await _database;
    await db.transaction((txn) async {
      final clients = await txn.query(
        'clients',
        columns: [
          'external_id',
          'external_branch_id',
          'route',
          'frequency',
          'lat',
          'lng',
        ],
        where: 'id = ?',
        whereArgs: [clientId],
        limit: 1,
      );
      if (clients.isEmpty) {
        throw const ClientCoordinateException('No se encontró el cliente.');
      }
      final client = clients.first;
      final clientCode = client['external_id']?.toString().trim() ?? '';
      final addressCode = client['external_branch_id']?.toString().trim() ?? '';
      if (clientCode.isEmpty || addressCode.isEmpty) {
        throw const ClientCoordinateException(
          'El cliente no tiene identificadores oficiales de cliente y domicilio.',
        );
      }

      final oldLatitude = (client['lat'] as num?)?.toDouble();
      final oldLongitude = (client['lng'] as num?)?.toDouble();
      final now = DateTime.now().toIso8601String();
      await txn.update(
        'clients',
        {'lat': latitude, 'lng': longitude},
        where: 'id = ?',
        whereArgs: [clientId],
      );
      await txn.insert('pending_client_coordinates', {
        'client_id': clientId,
        'external_id': clientCode,
        'external_branch_id': addressCode,
        'latitude': latitude,
        'longitude': longitude,
        'status': 'pending',
        'captured_at': now,
        'confirmed_at': null,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      await txn.insert('change_log', {
        'client_id': clientId,
        'route': client['route'],
        'frequency': client['frequency'],
        'change_type': 'move_location',
        'old_value': '(${oldLatitude ?? ''}, ${oldLongitude ?? ''})',
        'new_value': '($latitude, $longitude)',
        'created_at': now,
        'sent_at': null,
      });
    });
  }

  Future<bool> submitPending(
    int clientId,
    FrogClientCoordinateGateway gateway,
  ) async {
    final db = await _database;
    final rows = await db.query(
      'pending_client_coordinates',
      where: 'client_id = ? AND status = ?',
      whereArgs: [clientId, 'pending'],
      limit: 1,
    );
    if (rows.isEmpty) return false;

    final row = rows.first;
    final accepted = await gateway.submit(
      clientCode: row['external_id'].toString(),
      addressCode: row['external_branch_id'].toString(),
      latitude: (row['latitude'] as num).toDouble(),
      longitude: (row['longitude'] as num).toDouble(),
    );
    if (!accepted) return false;

    await db.update(
      'pending_client_coordinates',
      {'status': 'confirmed', 'confirmed_at': DateTime.now().toIso8601String()},
      where: 'client_id = ? AND status = ?',
      whereArgs: [clientId, 'pending'],
    );
    return true;
  }

  Future<bool> hasPendingCoordinates(int clientId) async {
    final db = await _database;
    final rows = await db.query(
      'pending_client_coordinates',
      columns: ['client_id'],
      where: 'client_id = ? AND status = ?',
      whereArgs: [clientId, 'pending'],
      limit: 1,
    );
    return rows.isNotEmpty;
  }
}
