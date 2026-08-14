import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_osm/services/commercial_context_resolver.dart';
import 'package:tracker_osm/services/commercial_data_access.dart';
import 'package:tracker_osm/services/product_availability_resolver.dart';

void main() {
  group('ProductAvailabilityResolver', () {
    test('resuelve productos para contexto y portafolio validos', () async {
      final resolver = ProductAvailabilityResolver(
        _FakeCommercialDataAccess(
          products: [
            const CommercialProductRecord({
              'PRODUC_CODIGO_K': 'PR001',
              'PRODUC_DESCRIPCION': 'Producto 1',
            }),
          ],
          multiplesByProduct: {
            'PR001': [
              const CommercialMultipleRecord({
                'PRODUC_CODIGO_K': 'PR001',
                'PROUND_CODIGO_K': 'CJ',
                'PROMUL_MULTIPLICA': 24,
                'PROMUL_PESO': 10,
                'PROMUL_BLOQUEAMODIF_FRACC': 1,
                'PRODUC_PZAXUND': 24,
              }),
            ],
          },
        ),
      );

      final result = await resolver.resolve(
        context: _context(),
        portfolioCode: 'P001',
      );

      expect(result.status, ProductAvailabilityStatus.available);
      expect(result.hasProducts, isTrue);
      expect(result.products, hasLength(1));
      expect(result.products.first.productCode, 'PR001');
      expect(result.products.first.portfolioCode, 'P001');
      expect(result.products.first.priceListCode, 'L001');
      expect(result.products.first.multiples, hasLength(1));
      expect(result.products.first.multiples.first.unitCode, 'CJ');
    });

    test('devuelve invalidInput para contexto invalido', () async {
      final resolver = ProductAvailabilityResolver(_FakeCommercialDataAccess());

      final result = await resolver.resolve(
        context: _context(priceListCode: null),
        portfolioCode: 'P001',
      );

      expect(result.status, ProductAvailabilityStatus.invalidInput);
      expect(result.products, isEmpty);
    });

    test(
      'devuelve portfolioUnavailable si el portafolio no esta en contexto',
      () async {
        final resolver = ProductAvailabilityResolver(
          _FakeCommercialDataAccess(),
        );

        final result = await resolver.resolve(
          context: _context(),
          portfolioCode: 'PX99',
        );

        expect(result.status, ProductAvailabilityStatus.portfolioUnavailable);
        expect(result.products, isEmpty);
      },
    );

    test('devuelve noProducts si DataAccess no encuentra productos', () async {
      final resolver = ProductAvailabilityResolver(
        _FakeCommercialDataAccess(products: const []),
      );

      final result = await resolver.resolve(
        context: _context(),
        portfolioCode: 'P001',
      );

      expect(result.status, ProductAvailabilityStatus.noProducts);
      expect(result.products, isEmpty);
    });

    test('devuelve dataAccessError ante error de acceso a datos', () async {
      final error = CommercialDataAccessException(
        kind: CommercialDataAccessFailureKind.incompatibleDatabase,
        message: 'no such table: PRO_PRODUCTO',
      );
      final resolver = ProductAvailabilityResolver(
        _FakeCommercialDataAccess(error: error),
      );

      final result = await resolver.resolve(
        context: _context(),
        portfolioCode: 'P001',
      );

      expect(result.status, ProductAvailabilityStatus.dataAccessError);
      expect(result.dataAccessException, same(error));
      expect(result.failureReason, 'no such table: PRO_PRODUCTO');
    });
  });
}

CommercialContext _context({String? priceListCode = 'L001'}) {
  return CommercialContext(
    clientCode: 'C001',
    addressCode: 'D001',
    priceListCode: priceListCode,
    portfolios: const CommercialPortfolioContext(
      standardPortfolioCode: 'P001',
      priorityPortfolioCode: 'PPRI',
      presalePortfolioCode: 'PPRE',
      priorityPresalePortfolioCode: 'PPRIPRE',
      suggestedPortfolioCode: 'PSUG',
      prioritySuggestedPortfolioCode: 'PPRISUG',
    ),
    channelCode: 'CAN',
    clientTypeCode: 'TIPO',
    discountGroup: 'G01',
    credit: const CommercialCreditContext(creditDays: 15, creditLimit: 2500),
    flags: const CommercialFlagsContext(
      taxExemptFlag: 0,
      managesChargesFlag: 1,
      discountsBeforeTaxesFlag: 1,
      iepsBreakdownFlag: 0,
    ),
    borderIvaFlag: 1,
    postalCode: '22000',
    taxes: const [],
    rawClientAddressFields: const {},
  );
}

class _FakeCommercialDataAccess implements CommercialDataReader {
  final List<CommercialProductRecord> products;
  final Map<String, List<CommercialMultipleRecord>> multiplesByProduct;
  final CommercialDataAccessException? error;

  _FakeCommercialDataAccess({
    this.products = const [],
    this.multiplesByProduct = const {},
    this.error,
  });

  @override
  Future<List<CommercialProductRecord>> getAvailableProductsForPortfolio({
    required String portfolioCode,
    required String priceListCode,
  }) async {
    final configuredError = error;
    if (configuredError != null) throw configuredError;
    return products;
  }

  @override
  Future<List<CommercialMultipleRecord>> getProductMultiples({
    required String productCode,
  }) async {
    final configuredError = error;
    if (configuredError != null) throw configuredError;
    return multiplesByProduct[productCode] ?? const [];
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

  @override
  Future<CommercialPriceRecord?> getPrice({
    required String priceListCode,
    required String productCode,
    required String unitCode,
    required String deliveryDate,
  }) {
    throw UnimplementedError();
  }
}
