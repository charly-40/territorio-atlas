import 'dart:math';

import '../models/order_capture.dart';

class OrderPersistenceDocument {
  final Map<String, Object?> visit;
  final Map<String, Object?> header;
  final List<Map<String, Object?>> details;

  const OrderPersistenceDocument({
    required this.visit,
    required this.header,
    required this.details,
  });
}

class OrderPersistenceMapper {
  const OrderPersistenceMapper();

  OrderPersistenceDocument map({
    required CalculatedOrder order,
    required String orderSeries,
    required int orderFolio,
    required int visitFolio,
    required int visitSequence,
    required DateTime operationDate,
    required DateTime deliveryDate,
    required DateTime openedAt,
    required DateTime closedAt,
  }) {
    final header = order.draft.header;
    final orderState = header.persistedOrder?.orderState ?? 0;
    final saleDate = _dateOnly(operationDate);
    final programmedDate = _dateOnly(deliveryDate);
    final startedAt = _dateTime(openedAt);
    final finishedAt = _dateTime(closedAt);
    final visitGuid = _uuidV4();
    final headerGuid = _uuidV4();

    return OrderPersistenceDocument(
      visit: {
        'SYSVIS_FOLIO_K': visitFolio,
        'CTECLI_CODIGO_K': header.clientCode,
        'CTEDIR_CODIGO_K': header.addressCode,
        'SYSVIS_FECHA': saleDate,
        'SYSVIS_HORA': startedAt,
        'SYSVIS_HORA_INI': startedAt,
        'SYSVIS_HORA_FIN': finishedAt,
        'SYSVIS_SECUENCIA': visitSequence,
        'SYSVIS_ENVIADO': 0,
        'CFGNOV_CODIGO_K': 0,
        'CFGVIS_CODIGO_K': 0,
        'SYSRUT_CODIGO_K': header.route,
        'VTARUT_CODIGO_K': header.route,
        'SYSVIS_LATITUD': null,
        'SYSVIS_LONGITUD': null,
        'S_GUID': visitGuid,
      },
      header: {
        'PEDCTE_SERIE_K': orderSeries,
        'PEDCTE_FOLIO_K': orderFolio,
        'SYSVIS_FOLIO_K': visitFolio,
        'CTECLI_CODIGO_K': header.clientCode,
        'CTEDIR_CODIGO_K': header.addressCode,
        'CTEDIR_CODIGO_ENT': header.addressCode,
        'PEDCTE_FECHAVTA': saleDate,
        'PEDCTE_FECHAPRO': programmedDate,
        'PEDCTE_FECHAENT': null,
        'PEDCTE_FECHAYHORA': finishedAt,
        'VTAPRL_CODIGO_K': header.priceListCode,
        'CFGPTF_CODIGO_K': header.portfolioCode,
        'PEDCTE_SUBTOTAL': order.totals.subtotal,
        'PEDCTE_DESCUENTOS': order.totals.discounts,
        'PEDCTE_IMPUESTOS': order.totals.taxes,
        'PEDCTE_TOTAL': order.totals.total,
        'PEDCTE_CREDDIAS': null,
        'PEDCTE_ENVIADO': 0,
        'PEDCTE_ESTADO': orderState,
        'PEDCTE_MAQEDO': null,
        'PEDCTE_OBSERVACION': '',
        'PEDCTE_REFERENCIA': '',
        'S_GUID': headerGuid,
      },
      details: order.lines
          .map((line) {
            final costParts = _costPartsFor(line);
            final promoFolio = _number(line.comboFolio) ?? 0;
            final capturedUnits = line.draftLine.unitQuantity;
            final capturedPieces = line.draftLine.pieceQuantity;
            return {
              'PEDCTE_SERIE_K': orderSeries,
              'PEDCTE_FOLIO_K': orderFolio,
              'PEDCTED_RENGLON_K': line.rowNumber,
              'PEDCTED_RENGLON': line.rowNumber,
              'PRODUC_CODIGO_K': line.draftLine.productCode,
              'PRODUC_CODIGO_ORIG': line.draftLine.productCode,
              'PROUND_CODIGO_K': line.draftLine.unitCode,
              'PEDCTED_CANTSOL_UNI': line.draftLine.unitQuantity,
              'PEDCTED_CANTSOL_PZA': line.draftLine.pieceQuantity,
              'PEDCTED_CANTPREV_UNI': line.quantity.saleUnitQuantity,
              'PEDCTED_CANTPREV_PZA': line.quantity.capturedPieces,
              'PEDCTED_CANTIDAD': line.quantity.effectiveQuantity,
              'PEDCTED_CANTMULT': _cantMultFor(
                line: line,
                capturedUnits: capturedUnits,
                capturedPieces: capturedPieces,
              ),
              'PEDCTED_COSTO': costParts.cost,
              'PEDCTED_COSTOLISTAAI': costParts.listCostAi,
              'PEDCTED_COSTOLISTADI': costParts.listCostDi,
              'PEDCTED_PRECIO': line.price.listPrice,
              'PEDCTED_PRECIOLISTA': line.price.listPrice,
              'PEDCTED_PRECIOLISTA_AI': line.price.priceIncludesTaxes
                  ? line.price.listPrice
                  : null,
              'PEDCTED_PRECIOLISTA_DI': line.price.priceIncludesTaxes
                  ? null
                  : line.price.listPrice,
              'PEDCTED_DESCUENTO': line.discountTotal,
              'PEDCTED_IMPUESTO': line.taxTotal,
              'PEDCTED_DESC1': 0,
              'PEDCTED_DESC1FOL': 0,
              'PEDCTED_DESC2': 0,
              'PEDCTED_DESC2FOL': 0,
              'PEDCTED_DESC3': 0,
              'PEDCTED_DESC3FOL': 0,
              'PEDCTED_DESCUND': 0,
              'PEDCTED_DESCUNDFOL': 0,
              'PEDCTED_SUBTOTAL': line.grossTotal,
              'PEDCTED_TOTAL': line.netTotal,
              'PEDCTED_TIPOVTA': 0,
              'PEDCTE_ESTADO': orderState,
              'PEDCTED_PROMOCION': line.comboFolio,
              'PEDCTED_COMBO': line.comboFolio,
              'PEDCTED_COMBOVECES': line.comboTimes,
              'PEDCTED_PROMOFOL': promoFolio,
              'PEDCTED_PROMONUM': 0,
              'PEDCTED_PROMOCANT': 0,
              'PEDCTED_PROMOVECES': line.comboTimes,
              'PEDCTED_PROMOREN': 0,
              'S_GUID': _uuidV4(),
            };
          })
          .toList(growable: false),
    );
  }

  num? _number(Object? value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '');
  }

  _FroidCostParts _costPartsFor(CalculatedOrderLine line) {
    final effectiveUnitCost = _effectiveUnitCost(line);
    final iva = _number(line.draftLine.productFields['PRODUC_IVA']) ?? 0;

    if (iva <= 0) {
      return _FroidCostParts(
        cost: effectiveUnitCost,
        listCostAi: effectiveUnitCost,
        listCostDi: effectiveUnitCost,
      );
    }

    if (line.price.priceIncludesTaxes) {
      final listCostDi = _roundFour(effectiveUnitCost);
      return _FroidCostParts(
        cost: listCostDi,
        listCostAi: _roundFour(effectiveUnitCost / (1 + iva)),
        listCostDi: listCostDi,
      );
    }

    final listCostAi = _roundFour(effectiveUnitCost);
    final listCostDi = _roundFour(effectiveUnitCost * (1 + iva));
    return _FroidCostParts(
      cost: listCostDi,
      listCostAi: listCostAi,
      listCostDi: listCostDi,
    );
  }

  num _effectiveUnitCost(CalculatedOrderLine line) {
    final quantity = line.quantity.effectiveQuantity;
    if (quantity != 0) {
      return _roundFour(line.netTotal / quantity);
    }
    return _roundFour(line.price.listPrice);
  }

  num _roundFour(num value) {
    return (value * 10000).round() / 10000;
  }

  num _froidCantMult({
    required num capturedUnits,
    required int capturedPieces,
    required num multiplier,
  }) {
    if (capturedUnits == 0 && capturedPieces > 0) return 0;
    return multiplier;
  }

  num _cantMultFor({
    required CalculatedOrderLine line,
    required num capturedUnits,
    required int capturedPieces,
  }) {
    final comboQuantity = line.comboConfiguredUnitQuantity;
    if (comboQuantity != null && comboQuantity.isFinite && comboQuantity > 0) {
      return comboQuantity;
    }
    return _froidCantMult(
      capturedUnits: capturedUnits,
      capturedPieces: capturedPieces,
      multiplier: line.draftLine.multiplier,
    );
  }

  String _dateOnly(DateTime date) {
    return date.toIso8601String().substring(0, 10);
  }

  String _dateTime(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }

  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0'));
    final value = hex.join();
    return [
      value.substring(0, 8),
      value.substring(8, 12),
      value.substring(12, 16),
      value.substring(16, 20),
      value.substring(20),
    ].join('-');
  }
}

class _FroidCostParts {
  final num cost;
  final num listCostAi;
  final num listCostDi;

  const _FroidCostParts({
    required this.cost,
    required this.listCostAi,
    required this.listCostDi,
  });
}
