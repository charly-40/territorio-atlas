import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_osm/models/order_capture.dart';
import 'package:tracker_osm/services/commercial_context_resolver.dart';
import 'package:tracker_osm/services/commercial_data_access.dart';
import 'package:tracker_osm/services/commercial_evaluator.dart';
import 'package:tracker_osm/services/product_code_normalizer.dart';

void main() {
  test('preserva la identidad FROID de codigos de cinco digitos', () {
    const normalizer = ProductCodeNormalizer();

    for (final code in ['16901', '16451', '16012', '15105', '16013']) {
      final normalized = normalizer.normalize(code);
      expect(normalized.originalCode, code);
      expect(normalized.baseCode, code);
      expect(normalized.variantCode, isNull);
    }
  });

  test('evalua precios con el codigo comercial seleccionado', () async {
    final dataAccess = _PriceDataAccess({
      '15105': 323.76,
      '16901': 101,
      '6013': 202,
      '402': 303,
    });
    final evaluator = CommercialEvaluator(dataAccess);

    for (final entry in {
      '15105': 323.76,
      '16901': 101,
      '6013': 202,
      '402': 303,
    }.entries) {
      final result = await evaluator.evaluate(
        draft: _draftFor(entry.key),
        context: _context(),
      );

      expect(result.validationMessages, isEmpty, reason: entry.key);
      expect(result.lines.single.price.listPrice, entry.value);
      expect(dataAccess.requestedProductCodes.last, entry.key);
    }
  });
}

OrderDraft _draftFor(String productCode) => OrderDraft(
  header: OrderDraftHeader(
    clientCode: 'C1',
    addressCode: 'D1',
    priceListCode: '4010008',
    portfolioCode: 'P1',
    openedAt: DateTime(2026, 9, 24),
    operationDate: DateTime(2026, 9, 24),
    deliveryDate: DateTime(2026, 9, 24),
    sessionId: null,
    atlasClientId: null,
    route: null,
    frequency: null,
  ),
  lines: [
    OrderDraftLine(
      productCode: productCode,
      baseProductCode: productCode,
      variantCode: null,
      productName: productCode,
      unitCode: productCode == '402' ? 'PZA' : 'CAJ',
      unitQuantity: 1,
      pieceQuantity: 0,
      multiplier: 1,
      isBaseUnit: true,
      piecesPerUnit: 1,
      minimumSaleUnit: 1,
      productFields: const {},
    ),
  ],
);

CommercialContext _context() => const CommercialContext(
  clientCode: 'C1',
  addressCode: 'D1',
  priceListCode: '4010008',
  portfolios: CommercialPortfolioContext(
    standardPortfolioCode: 'P1',
    priorityPortfolioCode: null,
    presalePortfolioCode: null,
    priorityPresalePortfolioCode: null,
    suggestedPortfolioCode: null,
    prioritySuggestedPortfolioCode: null,
  ),
  channelCode: null,
  clientTypeCode: null,
  discountGroup: null,
  credit: CommercialCreditContext(creditDays: null, creditLimit: null),
  flags: CommercialFlagsContext(
    taxExemptFlag: null,
    managesChargesFlag: null,
    discountsBeforeTaxesFlag: null,
    iepsBreakdownFlag: null,
  ),
  borderIvaFlag: null,
  postalCode: null,
  taxes: [],
  rawClientAddressFields: {},
);

class _PriceDataAccess implements CommercialDataReader {
  final Map<String, num> prices;
  final requestedProductCodes = <String>[];

  _PriceDataAccess(this.prices);

  @override
  Future<CommercialPriceRecord?> getPrice({
    required String priceListCode,
    required String productCode,
    required String unitCode,
    required String deliveryDate,
  }) async {
    requestedProductCodes.add(productCode);
    final price = prices[productCode];
    if (price == null) return null;
    return CommercialPriceRecord({
      'VTAPRL_CODIGO_K': priceListCode,
      'PRODUC_CODIGO_K': productCode,
      'PROUND_CODIGO_K': unitCode,
      'VTAPRE_PRECIO': price,
      'VTAPRE_FECHAINI': '2026-07-31',
      'VTAPRE_FECHAFIN': '2050-12-31',
      'VTAPRL_LISTAAIODI': 0,
    });
  }

  @override
  Future<CommercialClientAddress?> getClientAddress({
    required String clientCode,
    required String addressCode,
  }) => throw UnimplementedError();
  @override
  Future<List<CommercialTaxRecord>> getClientTaxes({
    required String clientCode,
  }) => throw UnimplementedError();
  @override
  Future<CommercialProductRecord?> getProduct({required String productCode}) =>
      throw UnimplementedError();
  @override
  Future<List<CommercialProductRecord>> getAvailableProductsForPortfolio({
    required String portfolioCode,
    required String priceListCode,
  }) => throw UnimplementedError();
  @override
  Future<List<CommercialMultipleRecord>> getProductMultiples({
    required String productCode,
  }) => throw UnimplementedError();
  @override
  Future<CommercialPortfolioRecord?> getPortfolioProduct({
    required String portfolioCode,
    required String productCode,
  }) => throw UnimplementedError();
  @override
  Future<bool> isProductInPortfolio({
    required String portfolioCode,
    required String productCode,
  }) => throw UnimplementedError();
}
