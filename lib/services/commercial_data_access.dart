import 'package:sqflite/sqflite.dart';

import 'commercial_read_only_connection.dart';

enum CommercialDataAccessFailureKind {
  queryError,
  missingColumn,
  incompatibleDatabase,
}

class CommercialDataAccessException implements Exception {
  final CommercialDataAccessFailureKind kind;
  final String message;

  const CommercialDataAccessException({
    required this.kind,
    required this.message,
  });

  @override
  String toString() => message;
}

class CommercialClientAddress {
  final Map<String, Object?> fields;

  const CommercialClientAddress(this.fields);

  String? get clientCode => _string('CTECLI_CODIGO_K');
  String? get addressCode => _string('CTEDIR_CODIGO_K');
  String? get priceListCode => _string('VTAPRL_CODIGO_K');
  String? get portfolioCode => _string('CFGPTF_CODIGO_K');
  String? get priorityPortfolioCode => _string('CFGPTF_CODIGO_K_PRI');
  String? get presalePortfolioCode => _string('CFGPTF_CODIGO_KPRE');
  String? get priorityPresalePortfolioCode => _string('CFGPTF_CODIGO_K_PRIPRE');
  String? get suggestedPortfolioCode => _string('CFGPTF_CODIGO_KPSUG');
  String? get prioritySuggestedPortfolioCode {
    return _string('CFGPTF_CODIGO_K_PRIPSUG');
  }

  String? get channelCode => _string('CTECAN_CODIGO_K');
  String? get clientTypeCode => _string('CTETPO_CODIGO_K');
  num? get creditDays => _number('CTECLI_DIASCREDITO');
  num? get creditLimit => _number('CTECLI_LIMITECREDI');
  String? get discountGroup => _string('CTEGPO_DESCUENTO');
  Object? get taxExemptFlag => fields['CTECLI_EXENTO'];
  Object? get managesChargesFlag => fields['CTECLI_MANEJACARGOS'];
  Object? get discountsBeforeTaxesFlag => fields['CTECLI_DSCANTIMP'];
  Object? get iepsBreakdownFlag => fields['CTECLI_DESGLOSAIEPS'];
  Object? get borderIvaFlag => fields['CTEDIR_IVAFRONTERA'];
  String? get postalCode => _string('CTEDIR_CP');

  String? _string(String key) => fields[key]?.toString();

  num? _number(String key) {
    final value = fields[key];
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '');
  }
}

class CommercialTaxRecord {
  final Map<String, Object?> fields;

  const CommercialTaxRecord(this.fields);

  String? get taxCode => fields['CFGIMP_CODIGO_K']?.toString();
  String? get taxType => fields['CFGIMP_TIPO']?.toString();
  num? get percentage {
    final value = fields['CFGIMP_PORCENTAJE'];
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '');
  }
}

class CommercialProductRecord {
  final Map<String, Object?> fields;

  const CommercialProductRecord(this.fields);

  String? get productCode => fields['PRODUC_CODIGO_K']?.toString();
}

class CommercialMultipleRecord {
  final Map<String, Object?> fields;

  const CommercialMultipleRecord(this.fields);

  String? get productCode => fields['PRODUC_CODIGO_K']?.toString();
  String? get unitCode => fields['PROUND_CODIGO_K']?.toString();
  num? get multiplier => _number('PROMUL_MULTIPLICA');
  num? get weight => _number('PROMUL_PESO');
  Object? get fractionModificationBlockedFlag {
    return fields['PROMUL_BLOQUEAMODIF_FRACC'];
  }

  num? get piecesPerUnit => _number('PRODUC_PZAXUND');

  num? _number(String key) {
    final value = fields[key];
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '');
  }
}

class CommercialPortfolioRecord {
  final Map<String, Object?> fields;

  const CommercialPortfolioRecord(this.fields);

  String? get portfolioCode => fields['CFGPTF_CODIGO_K']?.toString();
  String? get productCode => fields['PRODUC_CODIGO_K']?.toString();
}

class CommercialPriceRecord {
  final Map<String, Object?> fields;

  const CommercialPriceRecord(this.fields);

  String? get priceListCode => fields['VTAPRL_CODIGO_K']?.toString();
  String? get productCode => fields['PRODUC_CODIGO_K']?.toString();
  String? get unitCode => fields['PROUND_CODIGO_K']?.toString();
  num? get price {
    final value = fields['VTAPRE_PRECIO'];
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '');
  }

  String? get startDate => fields['VTAPRE_FECHAINI']?.toString();
  String? get endDate => fields['VTAPRE_FECHAFIN']?.toString();
  Object? get aiDiListFlag => fields['VTAPRL_LISTAAIODI'];
}

class CommercialNoSaleReasonRecord {
  final Map<String, Object?> fields;

  const CommercialNoSaleReasonRecord(this.fields);

  int? get code {
    final value = fields['CFGNOV_CODIGO_K'];
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  String get shortDescription {
    return fields['CFGNOV_DESCCORTA']?.toString().trim() ?? '';
  }

  String get description {
    return fields['CFGNOV_DESCRIPCION']?.toString().trim() ?? '';
  }

  String get displayText {
    final label = description.isNotEmpty ? description : shortDescription;
    final codeValue = code;
    if (codeValue == null) return label;
    return '$codeValue - $label';
  }
}

abstract class CommercialDataReader {
  Future<CommercialClientAddress?> getClientAddress({
    required String clientCode,
    required String addressCode,
  });

  Future<List<CommercialTaxRecord>> getClientTaxes({
    required String clientCode,
  });

  Future<CommercialProductRecord?> getProduct({required String productCode});

  Future<List<CommercialProductRecord>> getAvailableProductsForPortfolio({
    required String portfolioCode,
    required String priceListCode,
  });

  Future<List<CommercialMultipleRecord>> getProductMultiples({
    required String productCode,
  });

  Future<CommercialPortfolioRecord?> getPortfolioProduct({
    required String portfolioCode,
    required String productCode,
  });

  Future<bool> isProductInPortfolio({
    required String portfolioCode,
    required String productCode,
  });

  Future<CommercialPriceRecord?> getPrice({
    required String priceListCode,
    required String productCode,
    required String unitCode,
    required String deliveryDate,
  });
}

abstract class CommercialDynamicDataReader {
  Future<List<Map<String, Object?>>> selectRows(
    String sql, [
    List<Object?>? arguments,
  ]);
}

class CommercialDataAccess
    implements CommercialDataReader, CommercialDynamicDataReader {
  final CommercialReadOnlyConnection _connection;
  final Map<String, Set<String>> _tableColumnCache;

  CommercialDataAccess(this._connection) : _tableColumnCache = {};

  Future<CommercialClientAddress?> getClientAddress({
    required String clientCode,
    required String addressCode,
  }) async {
    final rows = await _select(
      '''
SELECT *
FROM CTE_CLIENTE
WHERE CTECLI_CODIGO_K = ?
  AND CTEDIR_CODIGO_K = ?
LIMIT 1
''',
      [clientCode, addressCode],
    );

    if (rows.isEmpty) return null;
    return CommercialClientAddress(_copyRow(rows.first));
  }

  Future<List<CommercialTaxRecord>> getClientTaxes({
    required String clientCode,
  }) async {
    if (!_hasDetectedTable('CTE_IMPUESTO')) {
      return const [];
    }

    final rows = await _select(
      '''
SELECT CFGIMP_CODIGO_K, CFGIMP_TIPO, CFGIMP_PORCENTAJE
FROM CTE_IMPUESTO
WHERE CTECLI_CODIGO_K = ?
''',
      [clientCode],
    );

    return rows
        .map((row) => CommercialTaxRecord(_copyRow(row)))
        .toList(growable: false);
  }

  Future<CommercialProductRecord?> getProduct({
    required String productCode,
  }) async {
    final rows = await _select(
      '''
SELECT *
FROM PRO_PRODUCTO
WHERE PRODUC_CODIGO_K = ?
LIMIT 1
''',
      [productCode],
    );

    if (rows.isEmpty) return null;
    return CommercialProductRecord(_copyRow(rows.first));
  }

  Future<List<CommercialProductRecord>> getAvailableProductsForPortfolio({
    required String portfolioCode,
    required String priceListCode,
  }) async {
    final rows = await _select(
      '''
SELECT DISTINCT PRO.*
FROM PRO_PRODUCTO PRO,
     PRO_PORTAFOLIO PORTAFOLIO,
     VTA_PRECIODET LISTA
WHERE PRO.PRODUC_CODIGO_K = PORTAFOLIO.PRODUC_CODIGO_K
  AND PRO.PRODUC_CODIGO_K = LISTA.PRODUC_CODIGO_K
  AND PORTAFOLIO.CFGPTF_CODIGO_K = ?
  AND LISTA.VTAPRL_CODIGO_K = ?
''',
      [portfolioCode, priceListCode],
    );

    return rows
        .map((row) => CommercialProductRecord(_copyRow(row)))
        .toList(growable: false);
  }

  Future<List<CommercialMultipleRecord>> getProductMultiples({
    required String productCode,
  }) async {
    final multipleColumns = await _readTableColumns('PRO_MULTIPLO');
    final productColumns = await _readTableColumns('PRO_PRODUCTO');
    _requireColumns(
      tableName: 'PRO_MULTIPLO',
      actualColumns: multipleColumns,
      requiredColumns: const [
        'PRODUC_CODIGO_K',
        'PROUND_CODIGO_K',
        'PROMUL_MULTIPLICA',
      ],
    );

    final selectedColumns = <String>[
      'MULTI.PRODUC_CODIGO_K',
      'MULTI.PROUND_CODIGO_K',
      'MULTI.PROMUL_MULTIPLICA',
    ];
    if (multipleColumns.contains('PROMUL_PESO')) {
      selectedColumns.add('MULTI.PROMUL_PESO');
    }
    if (multipleColumns.contains('PROMUL_BLOQUEAMODIF_FRACC')) {
      selectedColumns.add('MULTI.PROMUL_BLOQUEAMODIF_FRACC');
    }
    if (productColumns.contains('PRODUC_PZAXUND')) {
      selectedColumns.add('PRO.PRODUC_PZAXUND AS PRODUC_PZAXUND');
    }

    final rows = await _select(
      '''
SELECT ${selectedColumns.join(', ')}
FROM PRO_MULTIPLO MULTI
LEFT JOIN PRO_PRODUCTO PRO
  ON PRO.PRODUC_CODIGO_K = MULTI.PRODUC_CODIGO_K
WHERE MULTI.PRODUC_CODIGO_K = ?
''',
      [productCode],
    );

    return rows
        .map((row) => CommercialMultipleRecord(_copyRow(row)))
        .toList(growable: false);
  }

  Future<CommercialPortfolioRecord?> getPortfolioProduct({
    required String portfolioCode,
    required String productCode,
  }) async {
    final rows = await _select(
      '''
SELECT *
FROM PRO_PORTAFOLIO
WHERE CFGPTF_CODIGO_K = ?
  AND PRODUC_CODIGO_K = ?
LIMIT 1
''',
      [portfolioCode, productCode],
    );

    if (rows.isEmpty) return null;
    return CommercialPortfolioRecord(_copyRow(rows.first));
  }

  Future<bool> isProductInPortfolio({
    required String portfolioCode,
    required String productCode,
  }) async {
    final record = await getPortfolioProduct(
      portfolioCode: portfolioCode,
      productCode: productCode,
    );
    return record != null;
  }

  Future<CommercialPriceRecord?> getPrice({
    required String priceListCode,
    required String productCode,
    required String unitCode,
    required String deliveryDate,
  }) async {
    final rows = await _select(
      '''
SELECT VTAPRL_CODIGO_K,
       PRODUC_CODIGO_K,
       PROUND_CODIGO_K,
       VTAPRE_PRECIO,
       VTAPRE_FECHAINI,
       VTAPRE_FECHAFIN,
       VTAPRL_LISTAAIODI
FROM VTA_PRECIODET
WHERE VTAPRL_CODIGO_K = ?
  AND PRODUC_CODIGO_K = ?
  AND PROUND_CODIGO_K = ?
  AND DATE(?) BETWEEN DATE(VTAPRE_FECHAINI) AND DATE(VTAPRE_FECHAFIN)
ORDER BY DATE(VTAPRE_FECHAINI) DESC
LIMIT 1
''',
      [priceListCode, productCode, unitCode, deliveryDate],
    );

    if (rows.isEmpty) return null;
    return CommercialPriceRecord(_copyRow(rows.first));
  }

  Future<List<CommercialNoSaleReasonRecord>> getNoSaleReasons() async {
    if (!_hasDetectedTable('CFG_NOVENTA')) {
      return const [];
    }

    final columns = await _readTableColumns('CFG_NOVENTA');
    _requireColumns(
      tableName: 'CFG_NOVENTA',
      actualColumns: columns,
      requiredColumns: const ['CFGNOV_CODIGO_K'],
    );

    final selectedColumns = <String>['CFGNOV_CODIGO_K'];
    if (columns.contains('CFGNOV_DESCCORTA')) {
      selectedColumns.add('CFGNOV_DESCCORTA');
    }
    if (columns.contains('CFGNOV_DESCRIPCION')) {
      selectedColumns.add('CFGNOV_DESCRIPCION');
    }

    final rows = await _select('''
SELECT ${selectedColumns.join(', ')}
FROM CFG_NOVENTA
WHERE CFGNOV_CODIGO_K IS NOT NULL
ORDER BY CAST(CFGNOV_CODIGO_K AS INTEGER)
''', const []);

    return rows
        .map((row) => CommercialNoSaleReasonRecord(_copyRow(row)))
        .where((reason) => reason.code != null)
        .toList(growable: false);
  }

  Future<List<Map<String, Object?>>> selectRows(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    final rows = await _select(sql, arguments ?? const []);
    return rows.map(_copyRow).toList(growable: false);
  }

  Future<List<Map<String, Object?>>> _select(
    String sql,
    List<Object?> arguments,
  ) async {
    try {
      return await _connection.select(sql, arguments);
    } on DatabaseException catch (error) {
      throw CommercialDataAccessException(
        kind: _classifyDatabaseException(error),
        message: error.toString(),
      );
    } on CommercialReadOnlyConnectionException catch (error) {
      throw CommercialDataAccessException(
        kind: CommercialDataAccessFailureKind.queryError,
        message: error.message,
      );
    }
  }

  Map<String, Object?> _copyRow(Map<String, Object?> row) {
    return Map<String, Object?>.unmodifiable(row);
  }

  bool _hasDetectedTable(String tableName) {
    return _connection.validation.detectedTables.contains(tableName);
  }

  Future<Set<String>> _readTableColumns(String tableName) async {
    final cached = _tableColumnCache[tableName];
    if (cached != null) return cached;

    final rows = await _select(
      '''
SELECT sql
FROM sqlite_master
WHERE type = 'table'
  AND name = ?
LIMIT 1
''',
      [tableName],
    );
    final createStatement = rows.isEmpty
        ? ''
        : rows.first['sql']?.toString() ?? '';
    final columns = _parseCreateTableColumns(createStatement);
    _tableColumnCache[tableName] = columns;
    return columns;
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

  void _requireColumns({
    required String tableName,
    required Set<String> actualColumns,
    required List<String> requiredColumns,
  }) {
    final missing = requiredColumns
        .where((column) => !actualColumns.contains(column))
        .toList(growable: false);
    if (missing.isEmpty) return;

    throw CommercialDataAccessException(
      kind: CommercialDataAccessFailureKind.missingColumn,
      message:
          '$tableName no contiene columnas obligatorias: ${missing.join(', ')}.',
    );
  }

  CommercialDataAccessFailureKind _classifyDatabaseException(
    DatabaseException error,
  ) {
    final message = error.toString().toLowerCase();
    if (message.contains('no such column')) {
      return CommercialDataAccessFailureKind.missingColumn;
    }
    if (message.contains('no such table')) {
      return CommercialDataAccessFailureKind.incompatibleDatabase;
    }
    return CommercialDataAccessFailureKind.queryError;
  }
}
