import 'package:sqflite/sqflite.dart';

import '../models/order_capture.dart';
import '../models/order_ticket.dart';
import 'order_persistence_gateway.dart';

class OrderTicketDataService {
  const OrderTicketDataService();

  Future<OrderTicketData> load({
    required String databasePath,
    required PersistedOrderReference reference,
    required CalculatedOrder calculatedOrder,
    required String deliveryObservation,
  }) async {
    Database? database;
    try {
      database = await openDatabase(
        databasePath,
        readOnly: true,
        singleInstance: false,
      );

      final params = await _loadParams(database);
      final header = await _loadHeader(database, reference);
      if (header == null) {
        throw OrderPersistenceException(
          'No se encontro PED_CLIENTEENC para ${reference.orderSeries}-${reference.orderFolio}.',
        );
      }

      return OrderTicketData(
        reference: reference,
        order: calculatedOrder,
        companyName: _text(params['SYSEMP_DENCOMERCIAL']),
        companyRfc: _text(params['SYSEMP_RFC']),
        companyAddress: _joinNonEmpty([
          params['SYSUDN_DIRECCION'],
          params['SYSUDN_COLONIA'],
          params['SYSUDN_CIUDAD'],
        ]),
        presaleDate: _date(header['PEDCTE_FECHAVTA']),
        deliveryDate: _date(header['PEDCTE_FECHAPRO']),
        routeCode: calculatedOrder.draft.header.route?.toString() ?? '',
        employeeName: _text(params['CFGEPL_NOMBRE']),
        clientCode: _text(header['CTECLI_CODIGO_K']),
        businessName: _text(header['CTECLI_DENCOMERCIA']),
        clientName: _joinNonEmpty([
          header['CTEDIR_NOMBRE'],
          header['CTEDIR_APELLPAT'],
          header['CTEDIR_APELLMAT'],
        ]),
        clientAddress: _clientAddress(header),
        deliveryObservation: deliveryObservation.trim(),
      );
    } finally {
      await database?.close();
    }
  }

  Future<Map<String, Object?>> _loadParams(Database database) async {
    final rows = await database.rawQuery('''
SELECT SYSEMP_DENCOMERCIAL, SYSEMP_RFC,
       SYSUDN_DIRECCION, SYSUDN_COLONIA, SYSUDN_CIUDAD,
       CFGEPL_CODIGO_K, CFGEPL_NOMBRE
FROM SYS_PARAMETROS
LIMIT 1
''');
    return rows.isEmpty ? const {} : rows.first;
  }

  Future<Map<String, Object?>?> _loadHeader(
    Database database,
    PersistedOrderReference reference,
  ) async {
    final rows = await database.rawQuery(
      '''
SELECT ENC.PEDCTE_FECHAVTA, ENC.PEDCTE_FECHAPRO, ENC.PEDCTE_FECHAYHORA,
       ENC.CTECLI_CODIGO_K, ENC.CTEDIR_CODIGO_K,
       CLI.CTECLI_DENCOMERCIA, CLI.CTECLI_RAZONSOCIAL,
       CLI.CTEDIR_NOMBRE, CLI.CTEDIR_APELLPAT, CLI.CTEDIR_APELLMAT,
       CLI.CTEDIR_CALLE, CLI.CTEDIR_CALLENUMEXT, CLI.CTEDIR_COLONIA,
       CLI.CTEDIR_CP, LOC.MAPLOC_DESCCORTA, MUN.MAPMUN_DESCCORTA,
       EDO.MAPEDO_DESCCORTA
FROM PED_CLIENTEENC ENC
LEFT JOIN CTE_CLIENTE CLI
  ON CLI.CTECLI_CODIGO_K = ENC.CTECLI_CODIGO_K
 AND CLI.CTEDIR_CODIGO_K = ENC.CTEDIR_CODIGO_K
LEFT JOIN MAP_LOCALIDAD LOC
  ON LOC.MAPEDO_CODIGO_K = CLI.MAPEDO_CODIGO_K
 AND LOC.MAPMUN_CODIGO_K = CLI.MAPMUN_CODIGO_K
 AND LOC.MAPLOC_CODIGO_K = CLI.MAPLOC_CODIGO_K
LEFT JOIN MAP_MUNICIPIO MUN
  ON MUN.MAPEDO_CODIGO_K = CLI.MAPEDO_CODIGO_K
 AND MUN.MAPMUN_CODIGO_K = CLI.MAPMUN_CODIGO_K
LEFT JOIN MAP_ESTADO EDO
  ON EDO.MAPEDO_CODIGO_K = CLI.MAPEDO_CODIGO_K
WHERE ENC.PEDCTE_SERIE_K = ?
  AND CAST(ENC.PEDCTE_FOLIO_K AS INTEGER) = ?
  AND CAST(ENC.SYSVIS_FOLIO_K AS INTEGER) = ?
LIMIT 1
''',
      [
        reference.orderSeries,
        reference.orderFolio,
        reference.visitFolio,
      ],
    );
    return rows.isEmpty ? null : rows.first;
  }

  String _clientAddress(Map<String, Object?> row) {
    final street = _text(row['CTEDIR_CALLE']);
    final number = _text(row['CTEDIR_CALLENUMEXT']);
    final streetLine = _joinNonEmpty([
      street,
      number == '0' ? '' : number,
    ], separator: ' ');

    return _joinNonEmpty([
      streetLine,
      row['CTEDIR_COLONIA'],
      row['MAPLOC_DESCCORTA'],
      row['MAPMUN_DESCCORTA'],
      row['MAPEDO_DESCCORTA'],
      _postalCode(row['CTEDIR_CP']),
    ]);
  }

  String _postalCode(Object? value) {
    final text = _text(value);
    return text.isEmpty || text == '0' ? '' : 'CP $text';
  }

  String _date(Object? value) {
    final text = _text(value);
    if (text.isEmpty) return '';
    return text.split(RegExp(r'[ T]')).first;
  }

  String _joinNonEmpty(
    Iterable<Object?> values, {
    String separator = ', ',
  }) {
    final parts = <String>[];
    for (final value in values) {
      final text = _text(value);
      if (text.isEmpty || parts.contains(text)) continue;
      parts.add(text);
    }
    return parts.join(separator);
  }

  String _text(Object? value) {
    return value?.toString().trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
  }
}
