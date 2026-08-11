import 'database_helper.dart';
import '../services/operation_context_service.dart';

class ChangeLogRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  Future<void> insertChangeLog({
    required int clientId,
    required int route,
    required int frequency,
    required String changeType,
    required String oldValue,
    required String newValue,
    required String createdAt,
  }) async {
    final db = await _dbHelper.database;

    await db.insert('change_log', {
      'client_id': clientId,
      'route': route,
      'frequency': frequency,
      'change_type': changeType,
      'old_value': oldValue,
      'new_value': newValue,
      'created_at': createdAt,
    });
  }

  Future<List<Map<String, dynamic>>> getTodayChanges(String date) async {
    final db = await _dbHelper.database;
    final context = _contextSql('AND');

    return await db.rawQuery(
      '''
SELECT
  change_log.*,
  clients.external_id,
  clients.business_name,
  clients.lat AS client_lat,
  clients.lng AS client_lng
FROM change_log
LEFT JOIN clients
ON clients.id = change_log.client_id
WHERE change_log.created_at LIKE ?
${context.sql}
ORDER BY change_log.created_at DESC
''',
      ["$date%", ...context.args],
    );
  }

  Future<List<Map<String, dynamic>>> getWeekChanges(
    String start,
    String end,
  ) async {
    final db = await _dbHelper.database;
    final context = _contextSql('AND');

    return await db.rawQuery(
      '''
SELECT
  change_log.*,
  clients.external_id,
  clients.business_name,
  clients.lat AS client_lat,
  clients.lng AS client_lng
FROM change_log
LEFT JOIN clients
ON clients.id = change_log.client_id
WHERE date(change_log.created_at) BETWEEN date(?) AND date(?)
${context.sql}
ORDER BY change_log.created_at DESC
''',
      [start, end, ...context.args],
    );
  }

  Future<List<Map<String, dynamic>>> getErpSyncChanges({bool? sent}) async {
    final db = await _dbHelper.database;
    final context = _erpSyncContextSql();
    final sentWhere = sent == null
        ? '1 = 1'
        : sent
        ? 'change_log.sent_at IS NOT NULL'
        : 'change_log.sent_at IS NULL';

    return await db.rawQuery('''
SELECT
  change_log.*,
  clients.external_id,
  clients.business_name,
  clients.lat AS client_lat,
  clients.lng AS client_lng
FROM change_log
LEFT JOIN clients
ON clients.id = change_log.client_id
WHERE $sentWhere
${context.sql}
ORDER BY change_log.created_at DESC
''', context.args);
  }

  Future<void> markChangesAsSent(List<int> changeIds) async {
    if (changeIds.isEmpty) return;

    final db = await _dbHelper.database;
    final sentAt = DateTime.now().toIso8601String();
    final batch = db.batch();

    for (final id in changeIds) {
      batch.update(
        'change_log',
        {'sent_at': sentAt},
        where: 'id = ? AND sent_at IS NULL',
        whereArgs: [id],
      );
    }

    await batch.commit(noResult: true);
  }

  Future<Map<String, String>> getWeekRange([DateTime? reference]) async {
    final now = reference ?? DateTime.now();
    int diff = now.weekday - DateTime.wednesday;
    if (diff < 0) diff += 7;

    final start = now.subtract(Duration(days: diff));
    final end = start.add(const Duration(days: 6));

    return {'start': _formatDate(start), 'end': _formatDate(end)};
  }

  Future<List<Map<String, dynamic>>> getDailyLogs([DateTime? date]) async {
    final current = date ?? DateTime.now();
    final dateKey = _formatDate(current);

    final rows = await _fetchChanges('change_log.created_at LIKE ?', [
      "$dateKey%",
    ]);

    return _groupChangesByClient(rows);
  }

  Future<List<Map<String, dynamic>>> getWeeklyLogs([
    DateTime? reference,
  ]) async {
    final range = await getWeekRange(reference);
    final rows = await _fetchChanges(
      'date(change_log.created_at) BETWEEN date(?) AND date(?)',
      [range['start'], range['end']],
    );
    return _groupChangesByClient(rows);
  }

  Future<String> generatePlainTextReport(
    List<Map<String, dynamic>> groupedLogs, {
    required bool weekly,
    String? start,
    String? end,
  }) async {
    final buffer = StringBuffer();

    buffer.writeln('TERRITORIO ATLAS');
    buffer.writeln('OFICIO OPERATIVO CRS');
    buffer.writeln('');

    if (weekly) {
      buffer.writeln('BITÁCORA SEMANAL');
      if (start != null && end != null) {
        buffer.writeln('Periodo: $start a $end');
      }
    } else {
      final today = _formatDate(DateTime.now());
      buffer.writeln('BITÁCORA DIARIA');
      buffer.writeln('Fecha: $today');
    }

    buffer.writeln('');
    buffer.writeln('Movimientos detectados y validados por Territorio Atlas.');
    buffer.writeln('Favor de aplicar los siguientes cambios en CRS.');

    buffer.writeln('');
    buffer.writeln('==================================================');
    buffer.writeln('');

    if (groupedLogs.isEmpty) {
      buffer.writeln('No hay movimientos registrados.');
      return buffer.toString();
    }

    for (var cliente in groupedLogs) {
      final businessName = (cliente['business_name'] ?? '').toString().trim();

      final externalId = (cliente['external_id'] ?? '').toString().trim();

      final clientId = (cliente['client_id'] ?? '').toString().trim();

      final rawChanges = cliente['changes'] as List<Map<String, dynamic>>;

      final deletedName = rawChanges
          .where((change) => change['change_type'] == 'delete_client')
          .map((change) => (change['before'] ?? '').toString().trim())
          .firstWhere((value) => value.isNotEmpty, orElse: () => '');

      final hasDelete = rawChanges.any(
        (change) => change['change_type'] == 'delete_client',
      );

      final deletedExternalId = rawChanges
          .where((change) => change['change_type'] == 'delete_client')
          .map((change) => (change['after'] ?? '').toString().trim())
          .firstWhere((value) => value.isNotEmpty, orElse: () => '');

      final reportExternalId = externalId.isNotEmpty
          ? externalId
          : hasDelete
          ? deletedExternalId
          : '';

      final clientLabel = businessName.isNotEmpty
          ? businessName
          : deletedName.isNotEmpty
          ? deletedName
          : 'CLIENTE: ';
      buffer.writeln(' $clientLabel');

      buffer.writeln('CLIENTE: $clientLabel');

      if (reportExternalId.isNotEmpty) {
        buffer.writeln('ID ERP: $reportExternalId');
      } else if (hasDelete) {
        buffer.writeln('ID ERP: NO DISPONIBLE');
      } else {
        buffer.writeln('ID INTERNO: $clientId');
      }

      buffer.writeln('');

      final Map<String, Map<String, dynamic>> compacted = {};

      for (var change in rawChanges) {
        final type = (change['change_type'] ?? '').toString();

        final shouldCompact =
            type == 'move_location' ||
            type == 'order_changed' ||
            type == 'route_changed' ||
            type == 'frequency_changed';

        if (!shouldCompact) {
          compacted['${type}_${change['created_at']}'] = change;
          continue;
        }

        if (!compacted.containsKey(type)) {
          compacted[type] = Map<String, dynamic>.from(change);
        } else {
          compacted[type]!['after'] = change['after'];
          compacted[type]!['created_at'] = change['created_at'];
        }
      }

      final orderedChanges = compacted.values.toList()
        ..sort(
          (a, b) =>
              a['created_at'].toString().compareTo(b['created_at'].toString()),
        );

      for (var change in orderedChanges) {
        final line = _formatChangeLine(change);

        if (line.trim().isNotEmpty) {
          buffer.writeln(line);
        }
      }

      buffer.writeln('');
      buffer.writeln('--------------------------------------------------');
      buffer.writeln('');
    }

    return buffer.toString();
  }

  Future<List<Map<String, dynamic>>> _fetchChanges(
    String whereClause,
    List<Object?> whereArgs,
  ) async {
    final db = await _dbHelper.database;
    final context = _contextSql('AND');

    return await db.rawQuery(
      '''
SELECT
  change_log.client_id,
  change_log.change_type,
  change_log.old_value,
  change_log.new_value,
  change_log.created_at,
  clients.external_id,
  clients.business_name
FROM change_log
LEFT JOIN clients
ON clients.id = change_log.client_id
WHERE $whereClause
${context.sql}
ORDER BY change_log.client_id ASC, change_log.created_at ASC
''',
      [...whereArgs, ...context.args],
    );
  }

  List<Map<String, dynamic>> _groupChangesByClient(
    List<Map<String, dynamic>> rows,
  ) {
    final Map<String, Map<String, dynamic>> grouped = {};

    for (var row in rows) {
      final clientId = _asNullableInt(row['client_id']);
      final externalId = (row['external_id'] ?? '').toString();
      final businessName = (row['business_name'] ?? '').toString();
      final key = clientId != null
          ? clientId.toString()
          : externalId.isNotEmpty
          ? externalId
          : row['created_at'].toString();

      final entry = grouped.putIfAbsent(key, () {
        return {
          'client_id': clientId,
          'external_id': externalId,
          'business_name': businessName,
          'changes': <Map<String, dynamic>>[],
        };
      });

      final changeType = (row['change_type'] ?? '').toString();
      final label = _translateChangeType(changeType);

      (entry['changes'] as List<Map<String, dynamic>>).add({
        'change_type': changeType,
        'label': label,
        'before': (row['old_value'] ?? '').toString(),
        'after': (row['new_value'] ?? '').toString(),
        'created_at': row['created_at'],
      });
    }

    return grouped.values.toList();
  }

  String _translateChangeType(String type) {
    switch (type) {
      case 'create_client':
        return 'Cliente creado';
      case 'delete_client':
        return 'Cliente eliminado';
      case 'move_location':
        return 'Ubicación movida';
      case 'name_changed':
        return 'Nombre del negocio cambiado';
      case 'client_name_changed':
        return 'Nombre del cliente cambiado';
      case 'address_changed':
        return 'Dirección actualizada';
      case 'observations_changed':
        return 'Observaciones actualizadas';
      case 'phone_changed':
        return 'Telefono actualizado';
      case 'route_changed':
        return 'Ruta cambiada';
      case 'frequency_changed':
        return 'Frecuencia cambiada';
      case 'order_changed':
        return 'Orden en ruta modificada';
      default:
        return 'Cambio registrado';
    }
  }

  String _formatChangeLine(Map<String, dynamic> change) {
    final before = (change['before'] ?? '').toString().trim();
    final after = (change['after'] ?? '').toString().trim();
    final type = (change['change_type'] ?? '').toString();

    switch (type) {
      case 'create_client':
        return '- Registrar nuevo cliente en CRS.';

      case 'delete_client':
        return '- Eliminar cliente del recorrido operativo en CRS.';

      case 'move_location':
        return '''
- Actualizar coordenadas GPS:

  Coordenadas anteriores:
  $before

  Nuevas coordenadas:
  $after
''';

      case 'name_changed':
        return '''
- Actualizar nombre del negocio:

  Nombre anterior:
  $before

  Nuevo nombre:
  $after
''';

      case 'client_name_changed':
        return '''
- Actualizar nombre del cliente:

  Nombre anterior:
  $before

  Nuevo nombre:
  $after
''';

      case 'address_changed':
        return '''
- Actualizar dirección:

  Dirección anterior:
  $before

  Nueva dirección:
  $after
''';

      case 'observations_changed':
        return '''
- Actualizar observaciones del cliente:

  Observaciones anteriores:
  $before

  Nuevas observaciones:
  $after
''';

      case 'phone_changed':
        return '''
- Actualizar Telefono:

  Telefono anterior:
  $before

  Nuevo Telefono:
  $after
''';

      case 'route_changed':
        return '''
- Actualizar ruta operativa:

  Ruta anterior:
  $before

  Nueva ruta:
  $after
''';

      case 'frequency_changed':
        return '''
- Actualizar frecuencia de visita:

  Frecuencia anterior:
  $before

  Nueva frecuencia:
  $after
''';

      case 'order_changed':
        return '''
- Actualizar orden de visita:

  Orden anterior:
  $before

  Nuevo orden:
  $after
''';

      case 'resources_changed':
        return '''
- Actualizar recursos asignados:

  Recursos anteriores:
  $before

  Nuevos recursos:
  $after
''';

      default:
        return '''
- Revisar movimiento detectado por Territorio Atlas:

  Valor anterior:
  $before

  Nuevo valor:
  $after
''';
    }
  }

  String _formatDate(DateTime date) {
    return date.toIso8601String().substring(0, 10);
  }

  Future<void> cleanOldLogs() async {
    final db = await _dbHelper.database;

    final now = DateTime.now();

    int diff = now.weekday - DateTime.wednesday;

    if (diff < 0) diff += 7;

    final startOfWeek = now.subtract(Duration(days: diff));

    final start = DateTime(
      startOfWeek.year,
      startOfWeek.month,
      startOfWeek.day,
    );

    await db.delete(
      'change_log',
      where: 'created_at < ?',
      whereArgs: [start.toIso8601String()],
    );
  }

  Future<Map<String, int>> getTodayStats(String date) async {
    final db = await DatabaseHelper.instance.database;
    final context = _contextSql('AND');

    final result = await db.rawQuery(
      '''
SELECT change_type, COUNT(*) as total
FROM change_log
WHERE created_at LIKE ?
${context.sql}
GROUP BY change_type
''',
      ["$date%", ...context.args],
    );

    int created = 0;
    int moved = 0;
    int edited = 0;
    int deleted = 0;

    for (var r in result) {
      final type = r['change_type'];
      final total = _asInt(r['total']);

      if (type == "create_client") created += total;
      if (type == "move_location") moved += total;
      if (type == "delete_client") deleted += total;

      if (type == "name_changed" ||
          type == "client_name_changed" ||
          type == "address_changed" ||
          type == "observations_changed" ||
          type == "phone_changed" ||
          type == "route_changed" ||
          type == "frequency_changed" ||
          type == "order_changed" ||
          type == "resources_changed") {
        edited += total;
      }
    }

    return {
      "created": created,
      "moved": moved,
      "edited": edited,
      "deleted": deleted,
    };
  }

  Future<Map<String, int>> getWeekStats(String start, String end) async {
    final db = await DatabaseHelper.instance.database;
    final context = _contextSql('AND');

    final result = await db.rawQuery(
      '''
SELECT change_type, COUNT(*) as total
FROM change_log
WHERE date(created_at) BETWEEN ? AND ?
${context.sql}
GROUP BY change_type
''',
      [start, end, ...context.args],
    );

    int created = 0;
    int moved = 0;
    int edited = 0;
    int deleted = 0;

    for (var r in result) {
      final type = r['change_type'];
      final total = _asInt(r['total']);

      if (type == "create_client") created += total;
      if (type == "move_location") moved += total;
      if (type == "delete_client") deleted += total;

      if (type == "name_changed" ||
          type == "client_name_changed" ||
          type == "address_changed" ||
          type == "observations_changed" ||
          type == "phone_changed" ||
          type == "route_changed" ||
          type == "frequency_changed" ||
          type == "order_changed" ||
          type == "resources_changed") {
        edited += total;
      }
    }

    return {
      "created": created,
      "moved": moved,
      "edited": edited,
      "deleted": deleted,
    };
  }

  int _asInt(Object? value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  int? _asNullableInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  ({String sql, List<Object?> args}) _contextSql(String prefix) {
    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;

    if (route == null || frequency == null) {
      return (sql: '', args: <Object?>[]);
    }

    return (
      sql: ' $prefix change_log.route = ? AND change_log.frequency = ?',
      args: <Object?>[route, frequency],
    );
  }

  ({String sql, List<Object?> args}) _erpSyncContextSql() {
    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;

    if (route == null || frequency == null) {
      return (sql: '', args: <Object?>[]);
    }

    return (
      sql: '''
 AND (
   (
     clients.id IS NOT NULL
     AND clients.route = ?
     AND clients.frequency = ?
   )
   OR (
     clients.id IS NULL
     AND change_log.route = ?
     AND change_log.frequency = ?
   )
 )
''',
      args: <Object?>[route, frequency, route, frequency],
    );
  }
}
