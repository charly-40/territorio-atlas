import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_osm/services/commercial_data_access.dart';
import 'package:tracker_osm/services/price_engine.dart';

void main() {
  group('PriceEngine', () {
    test('resuelve precio por producto unidad lista y fecha', () async {
      final engine = PriceEngine(
        _FakeCommercialDataAccess(
          prices: {
            _key('L001', 'PR001', 'CJ', '2026-08-13'): _price(aiDiListFlag: 1),
          },
        ),
      );

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          priceListCode: 'L001',
          deliveryDate: '2026-08-13',
        ),
      );

      expect(result.status, PriceResolutionStatus.resolved);
      expect(result.price!.productCode, 'PR001');
      expect(result.price!.unitCode, 'CJ');
      expect(result.price!.priceListCode, 'L001');
      expect(result.price!.listPrice, 242);
      expect(result.price!.startDate, '2026-08-01');
      expect(result.price!.endDate, '2026-08-31');
    });

    test('devuelve priceNotFound para precio fuera de vigencia', () async {
      final engine = PriceEngine(_FakeCommercialDataAccess());

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          priceListCode: 'L001',
          deliveryDate: '2026-09-01',
        ),
      );

      expect(result.status, PriceResolutionStatus.priceNotFound);
      expect(result.price, isNull);
    });

    test('devuelve priceNotFound para producto unidad sin precio', () async {
      final engine = PriceEngine(_FakeCommercialDataAccess());

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: 'PR999',
          unitCode: 'CJ',
          priceListCode: 'L001',
          deliveryDate: '2026-08-13',
        ),
      );

      expect(result.status, PriceResolutionStatus.priceNotFound);
    });

    test('devuelve priceNotFound para lista inexistente', () async {
      final engine = PriceEngine(_FakeCommercialDataAccess());

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          priceListCode: 'L999',
          deliveryDate: '2026-08-13',
        ),
      );

      expect(result.status, PriceResolutionStatus.priceNotFound);
    });

    test('devuelve invalidInput para datos invalidos', () async {
      final engine = PriceEngine(_FakeCommercialDataAccess());

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: '',
          unitCode: 'CJ',
          priceListCode: 'L001',
          deliveryDate: '2026-08-13',
        ),
      );

      expect(result.status, PriceResolutionStatus.invalidInput);
    });

    test('conserva VTAPRL_LISTAAIODI como indicador', () async {
      final engine = PriceEngine(
        _FakeCommercialDataAccess(
          prices: {
            _key('L001', 'PR001', 'CJ', '2026-08-13'): _price(aiDiListFlag: 1),
          },
        ),
      );

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          priceListCode: 'L001',
          deliveryDate: '2026-08-13',
        ),
      );

      expect(result.status, PriceResolutionStatus.resolved);
      expect(result.price!.aiDiListFlag, 1);
      expect(result.price!.priceIncludesTaxes, isTrue);
    });

    test('no aplica tasa fija de IVA inventada', () async {
      final engine = PriceEngine(
        _FakeCommercialDataAccess(
          prices: {
            _key('L001', 'PR001', 'CJ', '2026-08-13'): _price(
              price: 242,
              aiDiListFlag: 1,
            ),
          },
        ),
      );

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          priceListCode: 'L001',
          deliveryDate: '2026-08-13',
        ),
      );

      expect(result.status, PriceResolutionStatus.resolved);
      expect(result.price!.listPrice, 242);
    });

    test('devuelve dataAccessError ante error de acceso a datos', () async {
      final error = CommercialDataAccessException(
        kind: CommercialDataAccessFailureKind.incompatibleDatabase,
        message: 'no such table: VTA_PRECIODET',
      );
      final engine = PriceEngine(_FakeCommercialDataAccess(error: error));

      final result = await engine.resolve(
        const PriceEngineInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          priceListCode: 'L001',
          deliveryDate: '2026-08-13',
        ),
      );

      expect(result.status, PriceResolutionStatus.dataAccessError);
      expect(result.dataAccessException, same(error));
    });
  });
}

String _key(
  String priceListCode,
  String productCode,
  String unitCode,
  String deliveryDate,
) {
  return '$priceListCode|$productCode|$unitCode|$deliveryDate';
}

CommercialPriceRecord _price({num price = 242, Object? aiDiListFlag = 1}) {
  return CommercialPriceRecord({
    'VTAPRL_CODIGO_K': 'L001',
    'PRODUC_CODIGO_K': 'PR001',
    'PROUND_CODIGO_K': 'CJ',
    'VTAPRE_PRECIO': price,
    'VTAPRE_FECHAINI': '2026-08-01',
    'VTAPRE_FECHAFIN': '2026-08-31',
    'VTAPRL_LISTAAIODI': aiDiListFlag,
  });
}

class _FakeCommercialDataAccess implements CommercialDataReader {
  final Map<String, CommercialPriceRecord> prices;
  final CommercialDataAccessException? error;

  _FakeCommercialDataAccess({this.prices = const {}, this.error});

  @override
  Future<CommercialPriceRecord?> getPrice({
    required String priceListCode,
    required String productCode,
    required String unitCode,
    required String deliveryDate,
  }) async {
    final configuredError = error;
    if (configuredError != null) throw configuredError;
    return prices[_key(priceListCode, productCode, unitCode, deliveryDate)];
  }

  @override
  Future<CommercialClientAddress?> getClientAddress({
    required String clientCode,
    required String addressCode,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<List<CommercialTaxRecord>> getClientTaxes({
    required String clientCode,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<CommercialProductRecord?> getProduct({required String productCode}) {
    throw UnimplementedError();
  }

  @override
  Future<List<CommercialProductRecord>> getAvailableProductsForPortfolio({
    required String portfolioCode,
    required String priceListCode,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<List<CommercialMultipleRecord>> getProductMultiples({
    required String productCode,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<CommercialPortfolioRecord?> getPortfolioProduct({
    required String portfolioCode,
    required String productCode,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<bool> isProductInPortfolio({
    required String portfolioCode,
    required String productCode,
  }) {
    throw UnimplementedError();
  }
}
