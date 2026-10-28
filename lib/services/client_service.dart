import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tracker_osm/dao/client_dao.dart';
import '../db/database_helper.dart';
import '../db/change_log_repository.dart';
import 'package:latlong2/latlong.dart';

class ClientService {
  final dao = ClientDao();
  final dbHelper = DatabaseHelper.instance;
  final changeLog = ChangeLogRepository();

  Future<void> _safeInsertChangeLog({
    required int clientId,
    required int route,
    required int frequency,
    required String changeType,
    required String oldValue,
    required String newValue,
    required String createdAt,
    ChangeLogRepository? repository,
  }) async {
    try {
      await (repository ?? changeLog).insertChangeLog(
        clientId: clientId,
        route: route,
        frequency: frequency,
        changeType: changeType,
        oldValue: oldValue,
        newValue: newValue,
        createdAt: createdAt,
      );
    } catch (error) {
      debugPrint(
        'ChangeLog insert skipped for client $clientId ($changeType): $error',
      );
    }
  }

  Future<int> insertClient(Map<String, dynamic> row) async {
    final db = await dbHelper.database;

    final frecuencia = _asInt(row['frequency']);
    final route = _asInt(row['route']);

    row['frequency'] = frecuencia;
    row['route'] = route;

    late int id;

    await db.transaction((txn) async {
      final result = await txn.rawQuery(
        '''
    SELECT MAX(route_order) as max_order
    FROM clients
    WHERE route = ? AND frequency = ?
    ''',
        [route, frecuencia],
      );

      final maxOrder = _asInt(
        result.isNotEmpty ? result.first['max_order'] : null,
      );
      row['route_order'] = maxOrder + 1;

      id = await txn.insert('clients', row);
    });

    await normalizeRouteOrder(route, frecuencia);

    await _safeInsertChangeLog(
      clientId: id,
      route: route,
      frequency: frecuencia,
      changeType: "create_client",
      oldValue: "",
      newValue: row['business_name']?.toString() ?? "",
      createdAt: DateTime.now().toIso8601String(),
    );

    return id;
  }

  Future<void> deleteClient(int clientId) async {
    final db = await dbHelper.database;

    // 1️⃣ Obtener frecuencia antes de borrar
    final result = await db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [clientId],
      limit: 1,
    );

    if (result.isEmpty) return;
    final client = result.first;
    final oldRoute = _asInt(client['route']);
    final oldFreq = _asInt(client['frequency']);
    final businessName = client['business_name']?.toString() ?? "";
    final externalId = client['external_id']?.toString().trim() ?? "";

    final frecuencia = _asInt(client['frequency']);
    final route = _asInt(client['route']);

    // 2️⃣ Borrar cliente
    await db.delete('clients', where: 'id = ?', whereArgs: [clientId]);
    await _safeInsertChangeLog(
      clientId: clientId,
      route: oldRoute,
      frequency: oldFreq,
      changeType: "delete_client",
      oldValue: businessName,
      newValue: externalId,
      createdAt: DateTime.now().toIso8601String(),
    );

    await normalizeRouteOrder(route, frecuencia);
  }

  Future<void> updateClient(
    int id,
    Map<String, dynamic> row, {
    bool normalizeOrder = true,
  }) async {
    final db = await dbHelper.database;

    // Obtener cliente actual
    final current = await db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (current.isEmpty) return;

    final oldOrder = _asInt(current.first['route_order']);
    final oldFreq = _asInt(current.first['frequency']);
    final oldRoute = _asInt(current.first['route']);
    final oldClient = current.first;

    final newFreq = row.containsKey('frequency')
        ? _asInt(row['frequency'], oldFreq)
        : oldFreq;
    final newRoute = row.containsKey('route')
        ? _asInt(row['route'], oldRoute)
        : oldRoute;
    final newOrder = row.containsKey('route_order')
        ? _asNullableInt(row['route_order'])
        : null;

    if (row.containsKey('frequency')) row['frequency'] = newFreq;
    if (row.containsKey('route')) row['route'] = newRoute;
    if (newOrder != null) row['route_order'] = newOrder;

    if (row.containsKey('lat')) row['lat'] = _asDouble(row['lat']);
    if (row.containsKey('lng')) row['lng'] = _asDouble(row['lng']);

    const resourceFields = [
      'has_fridge',
      'has_display',
      'has_cooler',
      'has_tables',
    ];
    for (final field in resourceFields) {
      if (row.containsKey(field)) {
        row[field] = _asInt(row[field], _asInt(oldClient[field]));
      }
    }

    bool nameChanged =
        row['business_name'] != null &&
        row['business_name'] != oldClient['business_name'];

    bool addressChanged =
        (row['street'] != null && row['street'] != oldClient['street']) ||
        (row['number'] != null && row['number'] != oldClient['number']) ||
        (row['colonia'] != null && row['colonia'] != oldClient['colonia']) ||
        (row['street1'] != null && row['street1'] != oldClient['street1']) ||
        (row['street2'] != null && row['street2'] != oldClient['street2']) ||
        (row['postal_code'] != null &&
            row['postal_code'] != oldClient['postal_code']);

    bool observationsChanged =
        row['observations'] != null &&
        row['observations'] != oldClient['observations'];

    bool phoneChanged =
        row['phone'] != null && row['phone'] != oldClient['phone'];

    bool routeChanged = row.containsKey('route') && newRoute != oldRoute;

    bool frequencyChanged = row.containsKey('frequency') && newFreq != oldFreq;

    bool locationChanged =
        row['lat'] != null &&
        row['lng'] != null &&
        (row['lat'] != oldClient['lat'] || row['lng'] != oldClient['lng']);

    bool orderChanged = newOrder != null && newOrder != oldOrder;

    final oldFullName =
        "${oldClient['client_name'] ?? ''} "
                "${oldClient['last_name_p'] ?? ''} "
                "${oldClient['last_name_m'] ?? ''}"
            .trim();

    final newFullName =
        "${row['client_name'] ?? oldClient['client_name'] ?? ''} "
                "${row['last_name_p'] ?? oldClient['last_name_p'] ?? ''} "
                "${row['last_name_m'] ?? oldClient['last_name_m'] ?? ''}"
            .trim();

    bool clientNameChanged = oldFullName != newFullName;

    bool resourcesChanged =
        (row['has_fridge'] ?? oldClient['has_fridge']) !=
            oldClient['has_fridge'] ||
        (row['has_display'] ?? oldClient['has_display']) !=
            oldClient['has_display'] ||
        (row['has_cooler'] ?? oldClient['has_cooler']) !=
            oldClient['has_cooler'] ||
        (row['has_tables'] ?? oldClient['has_tables']) !=
            oldClient['has_tables'];

    if (resourcesChanged) {
      String formatResources(Map<String, dynamic> c) {
        List<String> list = [];

        if ((c['has_fridge'] ?? 0) == 1) list.add("Enfriador");
        if ((c['has_display'] ?? 0) == 1) list.add("Exhibidor");
        if ((c['has_cooler'] ?? 0) == 1) list.add("Hielera");
        if ((c['has_tables'] ?? 0) == 1) list.add("Mesas");

        return list.isEmpty ? "Sin recursos" : list.join(", ");
      }

      final oldResources = formatResources(oldClient);

      final newClient = {...oldClient, ...row};

      final newResources = formatResources(newClient);

      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "resources_changed",
        oldValue: oldResources,
        newValue: newResources,
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    await db.transaction((txn) async {
      // Cambio de ruta o frecuencia
      if (newFreq != oldFreq || newRoute != oldRoute) {
        await txn.update(
          'clients',
          {'route_order': -1},
          where: 'id = ?',
          whereArgs: [id],
        );

        final origenClientes = await txn.query(
          'clients',
          where: 'route = ? AND frequency = ? AND route_order >= 0',
          whereArgs: [oldRoute, oldFreq],
          orderBy: 'route_order ASC',
        );

        for (int i = 0; i < origenClientes.length; i++) {
          await txn.update(
            'clients',
            {'route_order': i + 1},
            where: 'id = ?',
            whereArgs: [origenClientes[i]['id']],
          );
        }

        final result = await txn.rawQuery(
          '''
      SELECT COUNT(*) as total
      FROM clients
      WHERE route = ? AND frequency = ?
      ''',
          [newRoute, newFreq],
        );

        final total = _asInt(result.first['total']);
        row['route_order'] = total + 1;
      }
      // Cambio de orden dentro de la misma ruta
      else if (newOrder != null && newOrder != oldOrder) {
        await txn.update(
          'clients',
          {'route_order': -1},
          where: 'id = ?',
          whereArgs: [id],
        );

        if (newOrder > oldOrder) {
          await txn.rawUpdate(
            '''
        UPDATE clients
        SET route_order = route_order - 1
        WHERE route = ?
        AND frequency = ?
        AND route_order > ?
        AND route_order <= ?
        ''',
            [oldRoute, oldFreq, oldOrder, newOrder],
          );
        } else {
          await txn.rawUpdate(
            '''
        UPDATE clients
        SET route_order = route_order + 1
        WHERE route = ?
        AND frequency = ?
        AND route_order >= ?
        AND route_order < ?
        ''',
            [oldRoute, oldFreq, newOrder, oldOrder],
          );
        }

        row['route_order'] = newOrder;
      }

      // Guardar cambios
      await txn.update('clients', row, where: 'id = ?', whereArgs: [id]);
    });

    // Nombre
    if (nameChanged) {
      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "name_changed",
        oldValue: oldClient['business_name']?.toString() ?? "",
        newValue: row['business_name']?.toString() ?? "",
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    if (clientNameChanged) {
      final oldFullName =
          "${oldClient['client_name'] ?? ''} ${oldClient['last_name_p'] ?? ''} ${oldClient['last_name_m'] ?? ''}"
              .trim();

      final newFullName =
          "${row['client_name'] ?? oldClient['client_name'] ?? ''} "
                  "${row['last_name_p'] ?? oldClient['last_name_p'] ?? ''} "
                  "${row['last_name_m'] ?? oldClient['last_name_m'] ?? ''}"
              .trim();

      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "client_name_changed",
        oldValue: oldFullName,
        newValue: newFullName,
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    // Dirección
    String formatAddress(Map<String, dynamic> c) {
      final street = (c['street'] ?? '').toString().trim();
      final street1 = (c['street1'] ?? '').toString().trim();
      final street2 = (c['street2'] ?? '').toString().trim();
      final number = (c['number'] ?? '').toString().trim();
      final colonia = (c['colonia'] ?? '').toString().trim();
      final postal = (c['postal_code'] ?? '').toString().trim();

      final parts = <String>[];

      if (street.isNotEmpty) parts.add(street);
      if (number.isNotEmpty) parts.add("#$number");
      if (colonia.isNotEmpty) parts.add(colonia);

      final between = [
        if (street1.isNotEmpty) street1,
        if (street2.isNotEmpty) street2,
      ];

      if (between.isNotEmpty) {
        parts.add("Entre ${between.join(" y ")}");
      }

      if (postal.isNotEmpty) {
        parts.add("CP $postal");
      }

      return parts.join(", ");
    }

    if (addressChanged) {
      final oldAddress = formatAddress(oldClient);

      final newClient = {...oldClient, ...row};
      final newAddress = formatAddress(newClient);

      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "address_changed",
        oldValue: oldAddress,
        newValue: newAddress,
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    // Observaciones
    if (observationsChanged) {
      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "observations_changed",
        oldValue: oldClient['observations']?.toString() ?? "",
        newValue: row['observations']?.toString() ?? "",
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    if (phoneChanged) {
      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "phone_changed",
        oldValue: oldClient['phone']?.toString() ?? "",
        newValue: row['phone']?.toString() ?? "",
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    // Cambio de ruta
    if (routeChanged) {
      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "route_changed",
        oldValue: oldRoute.toString(),
        newValue: newRoute.toString(),
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    // Cambio de frecuencia
    if (frequencyChanged) {
      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "frequency_changed",
        oldValue: oldFreq.toString(),
        newValue: newFreq.toString(),
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    if (locationChanged) {
      final oldLat = _asDouble(oldClient['lat']);

      final oldLng = _asDouble(oldClient['lng']);

      final newLat = _asDouble(row['lat'] ?? oldClient['lat']);

      final newLng = _asDouble(row['lng'] ?? oldClient['lng']);

      final distance = const Distance().as(
        LengthUnit.Meter,
        LatLng(oldLat, oldLng),
        LatLng(newLat, newLng),
      );

      if (distance >= 10) {
        await _safeInsertChangeLog(
          clientId: id,
          route: oldRoute,
          frequency: oldFreq,
          changeType: "move_location",
          oldValue: "($oldLat, $oldLng)",
          newValue: "($newLat, $newLng)",
          createdAt: DateTime.now().toIso8601String(),
        );
      }
    }

    // Cambio de orden
    if (orderChanged) {
      await _safeInsertChangeLog(
        clientId: id,
        route: oldRoute,
        frequency: oldFreq,
        changeType: "order_changed",
        oldValue: oldOrder.toString(),
        newValue: row['route_order']?.toString() ?? "",
        createdAt: DateTime.now().toIso8601String(),
      );
    }

    if (normalizeOrder) {
      final grupoRoute = (newFreq != oldFreq || newRoute != oldRoute)
          ? newRoute
          : oldRoute;

      final grupoFreq = (newFreq != oldFreq || newRoute != oldRoute)
          ? newFreq
          : oldFreq;

      await normalizeRouteOrder(grupoRoute, grupoFreq);

      if (newRoute != oldRoute || newFreq != oldFreq) {
        await normalizeRouteOrder(oldRoute, oldFreq);
      }
    }
  }

  Future<void> normalizeRouteOrder(int route, int frequency) async {
    final db = await dbHelper.database;

    final rows = await db.query(
      'clients',
      where: 'route = ? AND frequency = ?',
      whereArgs: [route, frequency],
    );

    final clients = rows.map((row) => Map<String, dynamic>.from(row)).toList();

    if (clients.isEmpty) return;

    clients.sort((a, b) {
      final aOrder = _asInt(a['route_order']);
      final bOrder = _asInt(b['route_order']);
      final aKey = aOrder > 0 ? aOrder : 0x3fffffff;
      final bKey = bOrder > 0 ? bOrder : 0x3fffffff;

      if (aKey != bKey) return aKey.compareTo(bKey);
      return _asInt(a['id']).compareTo(_asInt(b['id']));
    });

    final batch = db.batch();
    var needsUpdate = false;

    for (int i = 0; i < clients.length; i++) {
      final currentOrder = _asInt(clients[i]['route_order']);
      final newOrder = i + 1;
      if (currentOrder != newOrder) {
        batch.update(
          'clients',
          {'route_order': newOrder},
          where: 'id = ?',
          whereArgs: [clients[i]['id']],
        );
        needsUpdate = true;
      }
    }

    if (needsUpdate) {
      await batch.commit(noResult: true);
    }
  }

  Future<void> updateClientOrder(int id, int newOrder) async {
    final db = await dbHelper.database;

    final client = await db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (client.isEmpty) return;

    final oldOrder = _asInt(client.first['route_order']);
    final route = _asInt(client.first['route']);
    final freq = _asInt(client.first['frequency']);

    if (newOrder == oldOrder) return;

    await db.transaction((txn) async {
      if (newOrder > oldOrder) {
        await txn.rawUpdate(
          '''
        UPDATE clients
        SET route_order = route_order - 1
        WHERE route = ?
        AND frequency = ?
        AND route_order > ?
        AND route_order <= ?
      ''',
          [route, freq, oldOrder, newOrder],
        );
      } else {
        await txn.rawUpdate(
          '''
        UPDATE clients
        SET route_order = route_order + 1
        WHERE route = ?
        AND frequency = ?
        AND route_order >= ?
        AND route_order < ?
      ''',
          [route, freq, newOrder, oldOrder],
        );
      }

      await txn.update(
        'clients',
        {'route_order': newOrder},
        where: 'id = ?',
        whereArgs: [id],
      );
    });

    await normalizeRouteOrder(route, freq);

    await _safeInsertChangeLog(
      clientId: id,
      route: route,
      frequency: freq,
      changeType: "order_changed",
      oldValue: oldOrder.toString(),
      newValue: newOrder.toString(),
      createdAt: DateTime.now().toIso8601String(),
      repository: ChangeLogRepository(),
    );
  }

  Future<Map<String, int>> importClients(
    List<Map<String, dynamic>> rows,
  ) async {
    final db = await dbHelper.database;
    final today = _todayIsoDate();

    int inserted = 0;
    int updated = 0;
    int ignored = 0;

    await db.transaction((txn) async {
      final existingRows = await txn.rawQuery('''
        SELECT
          id,
          external_id,
          external_branch_id,
          has_fridge,
          has_display,
          has_cooler,
          has_tables
        FROM clients
        WHERE external_id IS NOT NULL
        AND TRIM(external_id) <> ''
        ORDER BY id ASC
      ''');

      final existingClientsByErpIdentity = <String, Map<String, Object?>>{};
      for (final existingRow in existingRows) {
        final externalId = _normalizeExternalId(existingRow['external_id']);
        final externalBranchId = _normalizeExternalBranchId(
          existingRow['external_branch_id'],
        );
        final clientId = _asNullableInt(existingRow['id']);
        if (externalId != null && clientId != null) {
          existingClientsByErpIdentity.putIfAbsent(
            _erpIdentityKey(externalId, externalBranchId),
            () => existingRow,
          );
        }
      }

      for (final row in rows) {
        final externalId = _normalizeExternalId(row['external_id']);
        final externalBranchId = _normalizeExternalBranchId(
          row['external_branch_id'],
        );

        final lat = _asDouble(row['lat'], double.nan);
        final lng = _asDouble(row['lng'], double.nan);
        final freq = _asInt(row['frequency']);
        final isFroidClientImport = row['source_type'] == 'froid_client_import';
        final shouldMarkVisited = _asInt(row['froid_visitado_today']) == 1;

        if (externalId == null ||
            freq < 1 ||
            freq > 6 ||
            lat.isNaN ||
            lng.isNaN ||
            !_isValidLatitude(lat) ||
            !_isValidLongitude(lng)) {
          ignored++;
          continue;
        }

        final importRow = Map<String, dynamic>.from(row)
          ..['external_id'] = externalId
          ..['external_branch_id'] = externalBranchId
          ..['lat'] = lat
          ..['lng'] = lng
          ..['frequency'] = freq
          ..['route'] = _asInt(row['route'])
          ..['route_order'] = _asInt(row['route_order']);
        importRow.remove('source_type');
        importRow.remove('froid_visitado_today');

        final identityKey = _erpIdentityKey(externalId, externalBranchId);
        final existingClient = existingClientsByErpIdentity[identityKey];
        final existingClientId = _asNullableInt(existingClient?['id']);
        late final int clientId;

        if (existingClientId != null) {
          if (_normalizePhone(importRow['phone']).isEmpty) {
            importRow.remove('phone');
          }

          if (isFroidClientImport) {
            _preserveAtlasOwnedClientResources(importRow, existingClient!);
          }

          final pendingCoordinates = await txn.query(
            'pending_client_coordinates',
            columns: ['latitude', 'longitude'],
            where:
                'client_id = ? AND external_id = ? AND external_branch_id = ? AND status = ?',
            whereArgs: [
              existingClientId,
              externalId,
              externalBranchId,
              'pending',
            ],
            limit: 1,
          );
          if (pendingCoordinates.isNotEmpty) {
            importRow['lat'] = pendingCoordinates.first['latitude'];
            importRow['lng'] = pendingCoordinates.first['longitude'];
          }

          await txn.update(
            'clients',
            importRow,
            where: 'id = ?',
            whereArgs: [existingClientId],
          );

          clientId = existingClientId;
          updated++;
        } else {
          final insertedId = await txn.insert('clients', importRow);
          existingClientsByErpIdentity[identityKey] = {
            ...importRow,
            'id': insertedId,
          };
          clientId = insertedId;
          inserted++;
        }

        if (shouldMarkVisited) {
          await txn.insert('daily_route_tracking', {
            'date': today,
            'frequency': freq,
            'client_id': clientId,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    });

    return {'inserted': inserted, 'updated': updated, 'ignored': ignored};
  }

  Future<void> updateRouteOrderFromVisit(
    int route,
    int frequency,
    List<int> orderedClientIds,
  ) async {
    final db = await dbHelper.database;

    final allClients = await db.query(
      'clients',
      where: 'route = ? AND frequency = ?',
      whereArgs: [route, frequency],
      orderBy: 'route_order ASC',
    );

    final existingIds = allClients.map((c) => _asInt(c['id'])).toSet();
    final finalOrder = <int>[];

    for (final clientId in orderedClientIds) {
      if (existingIds.contains(clientId) && !finalOrder.contains(clientId)) {
        finalOrder.add(clientId);
      }
    }

    for (final client in allClients) {
      final clientId = _asInt(client['id']);
      if (!finalOrder.contains(clientId)) {
        finalOrder.add(clientId);
      }
    }

    final batch = db.batch();

    for (int i = 0; i < finalOrder.length; i++) {
      batch.update(
        'clients',
        {'route_order': i + 1},
        where: 'id = ?',
        whereArgs: [finalOrder[i]],
      );
    }

    await batch.commit(noResult: true);
    await normalizeRouteOrder(route, frequency);
  }

  Future<void> updateManualRouteOrder(
    int route,
    int frequency,
    List<int> orderedClientIds,
  ) async {
    final db = await dbHelper.database;

    final allClients = await db.query(
      'clients',
      where: 'route = ? AND frequency = ?',
      whereArgs: [route, frequency],
      orderBy: 'route_order ASC',
    );

    final existingIds = allClients.map((c) => _asInt(c['id'])).toSet();
    final finalOrder = <int>[];

    for (final clientId in orderedClientIds) {
      if (existingIds.contains(clientId) && !finalOrder.contains(clientId)) {
        finalOrder.add(clientId);
      }
    }

    for (final client in allClients) {
      final clientId = _asInt(client['id']);
      if (!finalOrder.contains(clientId)) {
        finalOrder.add(clientId);
      }
    }

    final oldOrders = {
      for (final client in allClients)
        _asInt(client['id']): _asInt(client['route_order']),
    };

    final changes = <Map<String, int>>[];

    await db.transaction((txn) async {
      final batch = txn.batch();

      for (int i = 0; i < finalOrder.length; i++) {
        final clientId = finalOrder[i];
        final newOrder = i + 1;
        final oldOrder = oldOrders[clientId] ?? 0;

        if (oldOrder != newOrder) {
          changes.add({
            'client_id': clientId,
            'old_order': oldOrder,
            'new_order': newOrder,
          });
        }

        batch.update(
          'clients',
          {'route_order': newOrder},
          where: 'id = ?',
          whereArgs: [clientId],
        );
      }

      await batch.commit(noResult: true);
    });

    for (final change in changes) {
      await _safeInsertChangeLog(
        clientId: change['client_id']!,
        route: route,
        frequency: frequency,
        changeType: "order_changed",
        oldValue: change['old_order'].toString(),
        newValue: change['new_order'].toString(),
        createdAt: DateTime.now().toIso8601String(),
        repository: ChangeLogRepository(),
      );
    }
  }

  int _asInt(Object? value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  bool _isValidLatitude(double value) => value >= -90 && value <= 90;

  bool _isValidLongitude(double value) => value >= -180 && value <= 180;

  String? _normalizeExternalId(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }

  String _normalizeExternalBranchId(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return '1';
    return text;
  }

  String _erpIdentityKey(String externalId, String externalBranchId) {
    return '$externalId::$externalBranchId';
  }

  String _normalizePhone(Object? value) {
    return value?.toString().trim() ?? '';
  }

  int? _asNullableInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  double _asDouble(Object? value, [double fallback = 0]) {
    if (value == null) return fallback;
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  String _todayIsoDate() {
    return DateTime.now().toIso8601String().substring(0, 10);
  }

  void _preserveAtlasOwnedClientResources(
    Map<String, dynamic> importRow,
    Map<String, Object?> existingClient,
  ) {
    const atlasOwnedFields = [
      'has_fridge',
      'has_display',
      'has_cooler',
      'has_tables',
    ];

    for (final field in atlasOwnedFields) {
      importRow[field] = existingClient[field];
    }
  }
}
