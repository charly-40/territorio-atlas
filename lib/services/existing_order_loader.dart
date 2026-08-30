import '../models/order_capture.dart';
import 'commercial_data_access.dart';
import 'product_code_normalizer.dart';

class ExistingOrderLoadResult {
  final PersistedOrderIdentity identity;
  final DateTime? operationDate;
  final DateTime? deliveryDate;
  final DateTime? openedAt;
  final num? persistedTotal;
  final List<OrderDraftLine> lines;

  const ExistingOrderLoadResult({
    required this.identity,
    required this.operationDate,
    required this.deliveryDate,
    required this.openedAt,
    required this.persistedTotal,
    required this.lines,
  });

  String get reference {
    return '${identity.orderSeries}-${identity.orderFolio}';
  }
}

class ExistingOrderLoader {
  final CommercialDataReader _dataAccess;
  final ProductCodeNormalizer _normalizer;

  const ExistingOrderLoader(
    this._dataAccess, {
    ProductCodeNormalizer normalizer = const ProductCodeNormalizer(),
  }) : _normalizer = normalizer;

  Future<ExistingOrderLoadResult?> loadLatestOpenOrder({
    required String clientCode,
    required String addressCode,
  }) async {
    final orders = await loadOpenOrders(
      clientCode: clientCode,
      addressCode: addressCode,
    );
    return orders.isEmpty ? null : orders.first;
  }

  Future<List<ExistingOrderLoadResult>> loadOpenOrders({
    required String clientCode,
    required String addressCode,
  }) async {
    final dynamicDataAccess = _dataAccess is CommercialDynamicDataReader
        ? _dataAccess as CommercialDynamicDataReader
        : null;
    if (dynamicDataAccess == null) return const [];
    final headerColumns = await _columns(dynamicDataAccess, 'PED_CLIENTEENC');
    if (!headerColumns.contains('CTECLI_CODIGO_K') ||
        !headerColumns.contains('CTEDIR_CODIGO_K') ||
        !headerColumns.contains('PEDCTE_SERIE_K') ||
        !headerColumns.contains('PEDCTE_FOLIO_K') ||
        !headerColumns.contains('SYSVIS_FOLIO_K')) {
      return const [];
    }

    final headerWhere = <String>['CTECLI_CODIGO_K = ?', 'CTEDIR_CODIGO_K = ?'];
    final headerArgs = <Object?>[clientCode, addressCode];
    if (headerColumns.contains('PEDCTE_ENVIADO')) {
      headerWhere.add('COALESCE(PEDCTE_ENVIADO, 0) = 0');
    }
    final headerOrder = [
      if (headerColumns.contains('PEDCTE_FECHAVTA'))
        'DATE(PEDCTE_FECHAVTA) DESC',
      'CAST(PEDCTE_FOLIO_K AS INTEGER) DESC',
    ].join(', ');

    final headers = await dynamicDataAccess.selectRows('''
SELECT *
FROM PED_CLIENTEENC
WHERE ${headerWhere.join(' AND ')}
ORDER BY $headerOrder
''', headerArgs);
    if (headers.isEmpty) return const [];

    final orders = <ExistingOrderLoadResult>[];
    for (final header in headers) {
      final order = await _loadOrderFromHeader(dynamicDataAccess, header);
      if (order != null) orders.add(order);
    }
    return List<ExistingOrderLoadResult>.unmodifiable(orders);
  }

  Future<ExistingOrderLoadResult?> _loadOrderFromHeader(
    CommercialDynamicDataReader dataAccess,
    Map<String, Object?> header,
  ) async {
    final series = _text(header['PEDCTE_SERIE_K']);
    final orderFolio = _integer(header['PEDCTE_FOLIO_K']);
    final visitFolio = _integer(header['SYSVIS_FOLIO_K']);
    final orderState = _integer(header['PEDCTE_ESTADO']) ?? 0;
    if (series.isEmpty || orderFolio == null || visitFolio == null) {
      return null;
    }

    final detailColumns = await _columns(dataAccess, 'PED_CLIENTEDET');
    if (!detailColumns.contains('PEDCTE_SERIE_K') ||
        !detailColumns.contains('PEDCTE_FOLIO_K')) {
      return null;
    }
    final detailWhere = <String>['PEDCTE_SERIE_K = ?', 'PEDCTE_FOLIO_K = ?'];
    final detailArgs = <Object?>[series, orderFolio];
    if (detailColumns.contains('PEDCTE_ESTADO')) {
      detailWhere.add('COALESCE(PEDCTE_ESTADO, 0) = ?');
      detailArgs.add(orderState);
    }
    final detailOrder = detailColumns.contains('PEDCTED_RENGLON_K')
        ? 'ORDER BY CAST(PEDCTED_RENGLON_K AS INTEGER)'
        : '';
    final detailRows = await dataAccess.selectRows('''
SELECT *
FROM PED_CLIENTEDET
WHERE ${detailWhere.join(' AND ')}
$detailOrder
''', detailArgs);

    final lines = <OrderDraftLine>[];
    for (final detail in detailRows) {
      final line = await _lineFromDetail(detail);
      if (line != null) lines.add(line);
    }

    return ExistingOrderLoadResult(
      identity: PersistedOrderIdentity(
        orderSeries: series,
        orderFolio: orderFolio,
        visitFolio: visitFolio,
        orderState: orderState,
      ),
      operationDate: _parseDate(header['PEDCTE_FECHAVTA']),
      deliveryDate:
          _parseDate(header['PEDCTE_FECHAENT']) ??
          _parseDate(header['PEDCTE_FECHAPRO']),
      openedAt: _parseDate(header['PEDCTE_FECHAYHORA']),
      persistedTotal: _persistedTotal(header, detailRows),
      lines: List<OrderDraftLine>.unmodifiable(lines),
    );
  }

  Future<OrderDraftLine?> _lineFromDetail(Map<String, Object?> detail) async {
    final productCode = _firstText([
      detail['PRODUC_CODIGO_ORIG'],
      detail['PRODUC_CODIGO_K'],
    ]);
    final unitCode = _text(detail['PROUND_CODIGO_K']);
    if (productCode.isEmpty || unitCode.isEmpty) return null;

    final normalized = _normalizer.normalize(productCode);
    final product =
        await _dataAccess.getProduct(productCode: productCode) ??
        await _dataAccess.getProduct(productCode: normalized.baseCode);
    final multiples = await _dataAccess.getProductMultiples(
      productCode: productCode,
    );
    final fallbackMultiples = multiples.isEmpty && normalized.hasVariant
        ? await _dataAccess.getProductMultiples(
            productCode: normalized.baseCode,
          )
        : multiples;
    final multiple = _multipleForUnit(fallbackMultiples, unitCode);
    final productFields = product?.fields ?? const <String, Object?>{};

    return OrderDraftLine(
      productCode: productCode,
      baseProductCode: normalized.baseCode,
      variantCode: normalized.variantCode,
      productName: _productName(productFields, productCode),
      unitCode: unitCode,
      unitQuantity:
          _number(detail['PEDCTED_CANTSOL_UNI']) ??
          _number(detail['PEDCTED_CANTPREV_UNI']) ??
          0,
      pieceQuantity:
          _integer(detail['PEDCTED_CANTSOL_PZA']) ??
          _integer(detail['PEDCTED_CANTPREV_PZA']) ??
          0,
      multiplier: multiple?.multiplier ?? 1,
      isBaseUnit: (multiple?.multiplier ?? 1) == 1,
      piecesPerUnit:
          multiple?.piecesPerUnit ?? _number(detail['PEDCTED_CANTMULT']) ?? 1,
      minimumSaleUnit: 1,
      productFields: productFields,
      comboFolio: _comboFolio(detail),
    );
  }

  CommercialMultipleRecord? _multipleForUnit(
    List<CommercialMultipleRecord> multiples,
    String unitCode,
  ) {
    for (final multiple in multiples) {
      if (_text(multiple.unitCode) == unitCode) return multiple;
    }
    return multiples.isEmpty ? null : multiples.first;
  }

  String? _comboFolio(Map<String, Object?> detail) {
    for (final key in const [
      'PEDCTED_PROMOFOL',
      'PEDCTED_COMBO',
      'PEDCTED_PROMOCION',
    ]) {
      final value = _text(detail[key]);
      if (value.isNotEmpty && value != '0') return value;
    }
    return null;
  }

  String _productName(Map<String, Object?> fields, String fallbackCode) {
    for (final key in const [
      'PRODUC_DESCRIPCION',
      'PRODUC_DESCRIP',
      'PRODUC_NOMBRE',
      'PRODUC_DESCCORTA',
      'PRODUC_DESCRIPCION_LARGA',
    ]) {
      final value = _text(fields[key]);
      if (value.isNotEmpty) return value;
    }
    return fallbackCode;
  }

  int? _integer(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '');
  }

  num? _number(Object? value) {
    if (value is num) return value;
    return num.tryParse(value?.toString().trim() ?? '');
  }

  String _text(Object? value) {
    return value?.toString().trim() ?? '';
  }

  String _firstText(List<Object?> values) {
    for (final value in values) {
      final text = _text(value);
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  DateTime? _parseDate(Object? value) {
    final text = _text(value);
    if (text.isEmpty) return null;
    return DateTime.tryParse(text) ??
        DateTime.tryParse(text.replaceFirst(' ', 'T'));
  }

  num? _persistedTotal(
    Map<String, Object?> header,
    List<Map<String, Object?>> detailRows,
  ) {
    final headerTotal = _firstNumber([
      header['PEDCTE_TOTAL'],
      header['PEDCTE_IMPORTE'],
    ]);
    if (headerTotal != null) return headerTotal;

    num total = 0;
    var foundValue = false;
    for (final detail in detailRows) {
      final detailTotal = _firstNumber([
        detail['PEDCTED_TOTAL'],
        detail['PEDCTED_IMPORTE'],
      ]);
      if (detailTotal != null) {
        total += detailTotal;
        foundValue = true;
        continue;
      }

      final quantity = _firstNumber([
        detail['PEDCTED_CANTSOL_UNI'],
        detail['PEDCTED_CANTPREV_UNI'],
      ]);
      final cost = _number(detail['PEDCTED_COSTO']);
      if (quantity != null && cost != null) {
        total += quantity * cost;
        foundValue = true;
      }
    }
    return foundValue ? total : null;
  }

  num? _firstNumber(List<Object?> values) {
    for (final value in values) {
      final number = _number(value);
      if (number != null) return number;
    }
    return null;
  }

  Future<Set<String>> _columns(
    CommercialDynamicDataReader dataAccess,
    String table,
  ) async {
    final rows = await dataAccess.selectRows(
      '''
SELECT sql
FROM sqlite_master
WHERE type = 'table'
  AND name = ?
LIMIT 1
''',
      [table],
    );
    final createStatement = rows.isEmpty
        ? ''
        : rows.first['sql']?.toString() ?? '';
    return _parseCreateTableColumns(createStatement);
  }

  Set<String> _parseCreateTableColumns(String createStatement) {
    final openIndex = createStatement.indexOf('(');
    final closeIndex = createStatement.lastIndexOf(')');
    if (openIndex < 0 || closeIndex <= openIndex) return const {};

    final body = createStatement.substring(openIndex + 1, closeIndex);
    final columns = <String>{};
    for (final definition in body.split(',')) {
      final trimmed = definition.trim();
      if (trimmed.isEmpty) continue;

      final name = trimmed.split(RegExp(r'\s+')).first.trim();
      final normalized = name.replaceAll('"', '').replaceAll('`', '');
      if (normalized.isEmpty || _isTableConstraint(normalized)) continue;
      columns.add(normalized);
    }
    return Set<String>.unmodifiable(columns);
  }

  bool _isTableConstraint(String token) {
    final upper = token.toUpperCase();
    return upper == 'PRIMARY' ||
        upper == 'FOREIGN' ||
        upper == 'UNIQUE' ||
        upper == 'CHECK' ||
        upper == 'CONSTRAINT';
  }
}
