import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../models/order_capture.dart';
import 'operational_date_resolver.dart';
import 'order_persistence_mapper.dart';

class OrderPersistenceException implements Exception {
  final String message;

  const OrderPersistenceException(this.message);

  @override
  String toString() => message;
}

class PersistedOrderReference {
  final String orderSeries;
  final int orderFolio;
  final int visitFolio;

  const PersistedOrderReference({
    required this.orderSeries,
    required this.orderFolio,
    required this.visitFolio,
  });
}

class NoSaleVisitInput {
  final String clientCode;
  final String addressCode;
  final int noSaleReasonCode;
  final int? route;
  final DateTime openedAt;
  final DateTime operationDate;
  final double? latitude;
  final double? longitude;

  const NoSaleVisitInput({
    required this.clientCode,
    required this.addressCode,
    required this.noSaleReasonCode,
    required this.route,
    required this.openedAt,
    required this.operationDate,
    this.latitude,
    this.longitude,
  });
}

class NoSaleVisitReference {
  final int visitFolio;

  const NoSaleVisitReference({required this.visitFolio});
}

class OrderPersistenceGateway {
  final String databasePath;
  final OrderPersistenceMapper _mapper;
  static const _explicitNullColumns = {
    'PEDCTE_FECHAENT',
    'PEDCTE_CREDDIAS',
    'PEDCTE_MAQEDO',
  };

  const OrderPersistenceGateway({
    required this.databasePath,
    OrderPersistenceMapper mapper = const OrderPersistenceMapper(),
  }) : _mapper = mapper;

  Future<PersistedOrderReference> save(CalculatedOrder order) async {
    if (!order.isValid) {
      throw OrderPersistenceException(
        'Pedido calculado invalido: ${order.validationMessages.join('; ')}',
      );
    }

    Database? database;
    try {
      database = await openDatabase(
        databasePath,
        readOnly: false,
        singleInstance: false,
      );

      return await database.transaction((txn) async {
        final operationDate = await _resolveOperationDate(
          txn,
          order.draft.header.operationDate,
        );
        final deliveryDate = await _resolveDeliveryDate(
          txn,
          operationDate,
          order.draft.header.deliveryDate,
          preserveExistingDate: order.draft.header.persistedOrder != null,
        );
        final existingOrder = order.draft.header.persistedOrder;
        final series =
            existingOrder?.orderSeries ?? await _resolveOrderSeries(txn);
        final visitFolio =
            existingOrder?.visitFolio ??
            await _nextIntFolio(txn, 'SYS_VISITA', ['SYSVIS_FOLIO_K']);
        final orderFolio =
            existingOrder?.orderFolio ?? await _nextOrderFolio(txn, series);
        final visitSequence = existingOrder == null
            ? await _nextVisitSequence(
                txn,
                order.draft.header.route,
                operationDate,
              )
            : 0;
        final closedAt = DateTime.now();
        final document = _mapper.map(
          order: order,
          orderSeries: series,
          orderFolio: orderFolio,
          visitFolio: visitFolio,
          visitSequence: visitSequence,
          operationDate: operationDate,
          deliveryDate: deliveryDate,
          openedAt: _withDate(order.draft.header.openedAt, operationDate),
          closedAt: _withDate(closedAt, operationDate),
        );

        if (existingOrder == null) {
          await _insertMapped(txn, 'SYS_VISITA', document.visit);
          await _insertMapped(txn, 'PED_CLIENTEENC', document.header);
        } else {
          await _updateExistingOrderHeader(
            txn,
            existingOrder: existingOrder,
            values: document.header,
          );
          await _deleteExistingOrderDetails(txn, existingOrder);
        }

        for (final detail in document.details) {
          await _insertMapped(txn, 'PED_CLIENTEDET', detail);
        }
        if (existingOrder == null) {
          await _markProgramVisit(
            txn,
            clientCode: order.draft.header.clientCode,
            addressCode: order.draft.header.addressCode,
            operationDate: operationDate,
          );
        }

        return PersistedOrderReference(
          orderSeries: series,
          orderFolio: orderFolio,
          visitFolio: visitFolio,
        );
      });
    } on OrderPersistenceException {
      rethrow;
    } catch (error) {
      throw OrderPersistenceException('No se pudo persistir el pedido: $error');
    } finally {
      await database?.close();
    }
  }

  Future<NoSaleVisitReference> saveNoSaleVisit(NoSaleVisitInput input) async {
    if (input.clientCode.trim().isEmpty) {
      throw const OrderPersistenceException('CTECLI_CODIGO_K es obligatorio.');
    }
    if (input.addressCode.trim().isEmpty) {
      throw const OrderPersistenceException('CTEDIR_CODIGO_K es obligatorio.');
    }
    if (input.noSaleReasonCode <= 0) {
      throw const OrderPersistenceException(
        'El motivo de no compra es obligatorio.',
      );
    }

    Database? database;
    try {
      database = await openDatabase(
        databasePath,
        readOnly: false,
        singleInstance: false,
      );

      return await database.transaction((txn) async {
        final operationDate = await _resolveOperationDate(
          txn,
          input.operationDate,
        );
        final visitFolio = await _nextIntFolio(txn, 'SYS_VISITA', [
          'SYSVIS_FOLIO_K',
        ]);
        final visitSequence = await _nextVisitSequence(
          txn,
          input.route,
          operationDate,
        );
        final openedAt = _withDate(input.openedAt, operationDate);
        final closedAt = _withDate(DateTime.now(), operationDate);
        final mapX = input.longitude?.toString() ?? '0';
        final mapY = input.latitude?.toString() ?? '0';

        await _insertMapped(txn, 'SYS_VISITA', {
          'SYSVIS_FOLIO_K': visitFolio,
          'CTECLI_CODIGO_K': input.clientCode,
          'CTEDIR_CODIGO_K': input.addressCode,
          'SYSVIS_FECHA': _dateOnly(operationDate),
          'SYSVIS_HORA': _dateTime(openedAt),
          'SYSVIS_HORA_INI': _dateTime(openedAt),
          'SYSVIS_HORA_FIN': _dateTime(closedAt),
          'SYSVIS_SECUENCIA': visitSequence,
          'SYSVIS_ENVIADO': 0,
          'CFGNOV_CODIGO_K': input.noSaleReasonCode,
          'CFGVIS_CODIGO_K': 0,
          'CFGTPO_CODIGO_K': 0,
          'SYSRUT_CODIGO_K': input.route,
          'VTARUT_CODIGO_K': input.route,
          'MAP_X': mapX,
          'MAP_Y': mapY,
          'SYSVIS_LATITUD': input.latitude,
          'SYSVIS_LONGITUD': input.longitude,
          'BITA_CODBARR': 0,
          'S_GUID': _uuidV4(),
        });

        await _markProgramVisit(
          txn,
          clientCode: input.clientCode,
          addressCode: input.addressCode,
          operationDate: operationDate,
        );

        return NoSaleVisitReference(visitFolio: visitFolio);
      });
    } on OrderPersistenceException {
      rethrow;
    } catch (error) {
      throw OrderPersistenceException(
        'No se pudo persistir la visita sin pedido: $error',
      );
    } finally {
      await database?.close();
    }
  }

  Future<DateTime> _resolveOperationDate(
    DatabaseExecutor txn,
    DateTime fallback,
  ) async {
    final columns = await _columns(txn, 'SYS_PARAMETROS');
    const candidates = OperationalDateResolver.dateColumnCandidates;
    final dateColumn = candidates.firstWhere(
      columns.contains,
      orElse: () => '',
    );
    if (dateColumn.isEmpty) return fallback;

    final rows = await txn.query(
      'SYS_PARAMETROS',
      columns: [dateColumn],
      limit: 1,
    );
    if (rows.isEmpty) return fallback;

    return OperationalDateResolver.parseDate(rows.first[dateColumn]) ??
        fallback;
  }

  Future<DateTime> _resolveDeliveryDate(
    DatabaseExecutor txn,
    DateTime operationDate,
    DateTime draftDate, {
    required bool preserveExistingDate,
  }) async {
    final operationDay = DateTime(
      operationDate.year,
      operationDate.month,
      operationDate.day,
    );
    if (preserveExistingDate &&
        DateTime(draftDate.year, draftDate.month, draftDate.day)
            .isAfter(operationDay)) {
      return draftDate;
    }

    final parameters = await txn.query(
      'SYS_PARAMETROS',
      columns: ['UDNPAR_TPOFECHAPREV'],
      limit: 1,
    );
    if (parameters.isEmpty ||
        _intValue(parameters.first['UDNPAR_TPOFECHAPREV']) != 1) {
      throw const OrderPersistenceException(
        'La fecha de entrega requiere UDNPAR_TPOFECHAPREV = 1.',
      );
    }

    // FROID uses the first calendar result without chronological ordering.
    final rows = await txn.rawQuery('''
SELECT SYSENT_FECHAENT
FROM SYS_ENTREGA
WHERE DATE(SYSENT_FECHAOPE) = ?
  AND DATE(SYSENT_FECHAENT) > ?
LIMIT 1
''', [_dateOnly(operationDay), _dateOnly(operationDay)]);
    final deliveryDate = rows.isEmpty
        ? null
        : OperationalDateResolver.parseDate(rows.first['SYSENT_FECHAENT']);
    if (deliveryDate == null) {
      throw OrderPersistenceException(
        'SYS_ENTREGA no contiene una fecha de entrega valida para '
        '${_dateOnly(operationDay)}.',
      );
    }
    return deliveryDate;
  }

  Future<int> _nextVisitSequence(
    DatabaseExecutor txn,
    int? route,
    DateTime operationDate,
  ) async {
    final columns = await _columns(txn, 'SYS_VISITA');
    if (!columns.contains('SYSVIS_SECUENCIA')) {
      throw const OrderPersistenceException(
        'SYS_VISITA no contiene SYSVIS_SECUENCIA.',
      );
    }

    final routeColumn = columns.contains('SYSRUT_CODIGO_K')
        ? 'SYSRUT_CODIGO_K'
        : columns.contains('VTARUT_CODIGO_K')
        ? 'VTARUT_CODIGO_K'
        : null;

    final where = <String>[];
    final args = <Object?>[];
    if (routeColumn != null && route != null) {
      where.add('$routeColumn = ?');
      args.add(route);
    }
    if (columns.contains('SYSVIS_FECHA')) {
      where.add('DATE(SYSVIS_FECHA) = DATE(?)');
      args.add(_dateOnly(operationDate));
    }

    final whereClause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await txn.rawQuery('''
SELECT MAX(CAST(SYSVIS_SECUENCIA AS INTEGER)) AS sequence
FROM SYS_VISITA
$whereClause
''', args);

    return _nextFromValue(rows.first['sequence']);
  }

  Future<String> _resolveOrderSeries(DatabaseExecutor txn) async {
    final columns = await _columns(txn, 'SYS_PARAMETROS');
    if (!columns.contains('PEDCTE_SERIE_K')) {
      throw const OrderPersistenceException(
        'SYS_PARAMETROS no contiene PEDCTE_SERIE_K.',
      );
    }
    final rows = await txn.query(
      'SYS_PARAMETROS',
      columns: ['PEDCTE_SERIE_K'],
      limit: 1,
    );
    final value = rows.isEmpty ? null : rows.first['PEDCTE_SERIE_K'];
    final series = value?.toString().trim() ?? '';
    if (series.isEmpty) {
      throw const OrderPersistenceException(
        'SYS_PARAMETROS.PEDCTE_SERIE_K esta vacio.',
      );
    }
    return series;
  }

  Future<int> _nextOrderFolio(DatabaseExecutor txn, String series) async {
    final columns = await _columns(txn, 'PED_CLIENTEENC');
    if (!columns.contains('PEDCTE_FOLIO_K')) {
      throw const OrderPersistenceException(
        'PED_CLIENTEENC no contiene PEDCTE_FOLIO_K.',
      );
    }
    if (!columns.contains('PEDCTE_SERIE_K')) {
      return _nextIntFolio(txn, 'PED_CLIENTEENC', ['PEDCTE_FOLIO_K']);
    }

    final rows = await txn.rawQuery(
      '''
SELECT MAX(CAST(PEDCTE_FOLIO_K AS INTEGER)) AS folio
FROM PED_CLIENTEENC
WHERE PEDCTE_SERIE_K = ?
''',
      [series],
    );
    return _nextFromValue(rows.first['folio']);
  }

  Future<int> _nextIntFolio(
    DatabaseExecutor txn,
    String table,
    List<String> candidateColumns,
  ) async {
    final columns = await _columns(txn, table);
    final folioColumn = candidateColumns.firstWhere(
      columns.contains,
      orElse: () => '',
    );
    if (folioColumn.isEmpty) {
      throw OrderPersistenceException(
        '$table no contiene columna de folio requerida.',
      );
    }
    final rows = await txn.rawQuery(
      'SELECT MAX(CAST($folioColumn AS INTEGER)) AS folio FROM $table',
    );
    return _nextFromValue(rows.first['folio']);
  }

  Future<void> _markProgramVisit(
    DatabaseExecutor txn, {
    required String clientCode,
    required String addressCode,
    required DateTime operationDate,
  }) async {
    const table = 'CTE_PROGRAMA';
    final columns = await _columns(txn, table);
    const requiredColumns = {
      'CTECLI_CODIGO_K',
      'CTEDIR_CODIGO_K',
      'CTEPRO_DIA_K',
      'CTEPRO_TIPO_K',
      'CTEPRO_VISITADO',
    };
    if (!columns.containsAll(requiredColumns)) return;

    final args = <Object?>[
      clientCode,
      addressCode,
      _dateOnly(operationDate),
      0,
    ];
    final matches = await txn.rawQuery('''
SELECT COUNT(*) AS count
FROM CTE_PROGRAMA
WHERE CTECLI_CODIGO_K = ?
  AND CTEDIR_CODIGO_K = ?
  AND DATE(CTEPRO_DIA_K) = DATE(?)
  AND CTEPRO_TIPO_K = ?
''', args);
    final count = _intValue(matches.first['count']);
    if (count == 0) return;
    if (count > 1) {
      throw const OrderPersistenceException(
        'CTE_PROGRAMA contiene mas de una programacion para la visita.',
      );
    }

    await txn.update(
      table,
      {'CTEPRO_VISITADO': 1},
      where: '''
CTECLI_CODIGO_K = ?
AND CTEDIR_CODIGO_K = ?
AND DATE(CTEPRO_DIA_K) = DATE(?)
AND CTEPRO_TIPO_K = ?
''',
      whereArgs: args,
    );
  }

  Future<void> _updateExistingOrderHeader(
    DatabaseExecutor txn, {
    required PersistedOrderIdentity existingOrder,
    required Map<String, Object?> values,
  }) async {
    const table = 'PED_CLIENTEENC';
    final columns = await _columns(txn, table);
    final mapped = _mappedValues(columns, values);
    mapped.remove('PEDCTE_SERIE_K');
    mapped.remove('PEDCTE_FOLIO_K');
    mapped.remove('PEDCTE_ESTADO');
    mapped.remove('SYSVIS_FOLIO_K');
    mapped.remove('S_GUID');

    if (mapped.isEmpty) {
      throw const OrderPersistenceException(
        'PED_CLIENTEENC no tiene campos actualizables para editar pedido.',
      );
    }

    final where = _orderWhere(columns);
    final args = _orderWhereArgs(existingOrder, columns);
    final updated = await txn.update(
      table,
      mapped,
      where: where,
      whereArgs: args,
    );
    if (updated != 1) {
      throw OrderPersistenceException(
        'No se pudo actualizar el pedido existente '
        '${existingOrder.orderSeries}-${existingOrder.orderFolio}.',
      );
    }
  }

  Future<void> _deleteExistingOrderDetails(
    DatabaseExecutor txn,
    PersistedOrderIdentity existingOrder,
  ) async {
    const table = 'PED_CLIENTEDET';
    final columns = await _columns(txn, table);
    final where = _orderWhere(columns);
    final args = _orderWhereArgs(existingOrder, columns);
    await txn.delete(table, where: where, whereArgs: args);
  }

  int _nextFromValue(Object? value) {
    if (value is int) return value + 1;
    if (value is num) return value.toInt() + 1;
    return (int.tryParse(value?.toString() ?? '') ?? 0) + 1;
  }

  int _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _dateOnly(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  String _dateTime(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }

  DateTime _withDate(DateTime value, DateTime date) {
    return DateTime(
      date.year,
      date.month,
      date.day,
      value.hour,
      value.minute,
      value.second,
    );
  }

  Future<void> _insertMapped(
    DatabaseExecutor txn,
    String table,
    Map<String, Object?> candidateValues,
  ) async {
    final columns = await _columns(txn, table);
    if (columns.isEmpty) {
      throw OrderPersistenceException('$table no existe o no tiene columnas.');
    }
    final values = _mappedValues(columns, candidateValues);
    if (values.isEmpty) {
      throw OrderPersistenceException(
        '$table no comparte campos confirmados con el mapper.',
      );
    }
    await txn.insert(table, values);
  }

  Future<Set<String>> _columns(DatabaseExecutor txn, String table) async {
    final rows = await txn.rawQuery('PRAGMA table_info($table)');
    return rows
        .map((row) => row['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toSet();
  }

  Map<String, Object?> _mappedValues(
    Set<String> columns,
    Map<String, Object?> candidateValues,
  ) {
    final values = <String, Object?>{};
    for (final entry in candidateValues.entries) {
      if (columns.contains(entry.key) &&
          (entry.value != null || _explicitNullColumns.contains(entry.key))) {
        values[entry.key] = entry.value;
      }
    }
    return values;
  }

  String _orderWhere(Set<String> columns) {
    final clauses = <String>[];
    if (columns.contains('PEDCTE_SERIE_K')) clauses.add('PEDCTE_SERIE_K = ?');
    if (columns.contains('PEDCTE_FOLIO_K')) clauses.add('PEDCTE_FOLIO_K = ?');
    if (columns.contains('PEDCTE_ESTADO')) clauses.add('PEDCTE_ESTADO = ?');
    if (clauses.isEmpty) {
      throw const OrderPersistenceException(
        'La tabla de pedido no contiene claves de documento esperadas.',
      );
    }
    return clauses.join(' AND ');
  }

  List<Object?> _orderWhereArgs(
    PersistedOrderIdentity existingOrder,
    Set<String> columns,
  ) {
    final args = <Object?>[];
    if (columns.contains('PEDCTE_SERIE_K')) args.add(existingOrder.orderSeries);
    if (columns.contains('PEDCTE_FOLIO_K')) args.add(existingOrder.orderFolio);
    if (columns.contains('PEDCTE_ESTADO')) args.add(existingOrder.orderState);
    return args;
  }

  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int value) => value.toRadixString(16).padLeft(2, '0');
    final chars = bytes.map(hex).join();
    return [
      chars.substring(0, 8),
      chars.substring(8, 12),
      chars.substring(12, 16),
      chars.substring(16, 20),
      chars.substring(20),
    ].join('-');
  }
}
