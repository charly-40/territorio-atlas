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

class CommercialDataAccess implements CommercialDataReader {
  final CommercialReadOnlyConnection _connection;

  const CommercialDataAccess(this._connection);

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
    final rows = await _select(
      '''
SELECT PRODUC_CODIGO_K,
       PROUND_CODIGO_K,
       PROMUL_MULTIPLICA,
       PROMUL_PESO,
       PROMUL_BLOQUEAMODIF_FRACC,
       PRODUC_PZAXUND
FROM PRO_MULTIPLO
WHERE PRODUC_CODIGO_K = ?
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
