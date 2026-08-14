import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_osm/services/commercial_context_resolver.dart';
import 'package:tracker_osm/services/commercial_data_access.dart';

void main() {
  group('CommercialContextResolver', () {
    test('resuelve contexto cuando cliente y direccion existen', () async {
      final resolver = CommercialContextResolver(
        _FakeCommercialDataAccess(
          clientAddress: _clientAddress(),
          taxes: [_tax('IVA', 16), _tax('IEPS', 8)],
        ),
      );

      final result = await resolver.resolve(
        clientCode: ' C001 ',
        addressCode: ' D001 ',
      );

      expect(result.status, CommercialContextResolutionStatus.resolved);
      expect(result.isResolved, isTrue);

      final context = result.context!;
      expect(context.clientCode, 'C001');
      expect(context.addressCode, 'D001');
      expect(context.priceListCode, 'L001');
      expect(context.portfolios.standardPortfolioCode, 'P001');
      expect(context.portfolios.priorityPortfolioCode, 'PPRI');
      expect(context.portfolios.presalePortfolioCode, 'PPRE');
      expect(context.portfolios.priorityPresalePortfolioCode, 'PPRIPRE');
      expect(context.portfolios.suggestedPortfolioCode, 'PSUG');
      expect(context.portfolios.prioritySuggestedPortfolioCode, 'PPRISUG');
      expect(context.channelCode, 'CAN');
      expect(context.clientTypeCode, 'TIPO');
      expect(context.discountGroup, 'G01');
      expect(context.credit.creditDays, 15);
      expect(context.credit.creditLimit, 2500.5);
      expect(context.flags.taxExemptFlag, 0);
      expect(context.flags.managesChargesFlag, 1);
      expect(context.flags.discountsBeforeTaxesFlag, 1);
      expect(context.flags.iepsBreakdownFlag, 0);
      expect(context.borderIvaFlag, 1);
      expect(context.postalCode, '22000');
      expect(context.taxes, hasLength(2));
      expect(context.taxes.first.taxCode, 'IVA');
    });

    test('devuelve notFound cuando cliente direccion no existe', () async {
      final resolver = CommercialContextResolver(
        _FakeCommercialDataAccess(clientAddress: null),
      );

      final result = await resolver.resolve(
        clientCode: 'C999',
        addressCode: 'D999',
      );

      expect(result.status, CommercialContextResolutionStatus.notFound);
      expect(result.context, isNull);
    });

    test('resuelve contexto con lista vacia cuando no hay impuestos', () async {
      final resolver = CommercialContextResolver(
        _FakeCommercialDataAccess(clientAddress: _clientAddress(), taxes: []),
      );

      final result = await resolver.resolve(
        clientCode: 'C001',
        addressCode: 'D001',
      );

      expect(result.status, CommercialContextResolutionStatus.resolved);
      expect(result.context!.taxes, isEmpty);
      expect(result.context!.hasTaxes, isFalse);
    });

    test('conserva multiples registros de impuestos sin calcularlos', () async {
      final resolver = CommercialContextResolver(
        _FakeCommercialDataAccess(
          clientAddress: _clientAddress(),
          taxes: [_tax('IVA', 16), _tax('IEPS', 8), _tax('RET', 4)],
        ),
      );

      final result = await resolver.resolve(
        clientCode: 'C001',
        addressCode: 'D001',
      );

      expect(result.status, CommercialContextResolutionStatus.resolved);
      expect(result.context!.taxes.map((tax) => tax.taxCode), [
        'IVA',
        'IEPS',
        'RET',
      ]);
      expect(result.context!.taxes.map((tax) => tax.percentage), [16, 8, 4]);
    });

    test('conserva nulls de campos opcionales', () async {
      final resolver = CommercialContextResolver(
        _FakeCommercialDataAccess(clientAddress: _clientAddressWithNulls()),
      );

      final result = await resolver.resolve(
        clientCode: 'C001',
        addressCode: 'D001',
      );

      expect(result.status, CommercialContextResolutionStatus.resolved);
      expect(result.context!.priceListCode, isNull);
      expect(result.context!.portfolios.standardPortfolioCode, isNull);
      expect(result.context!.credit.creditDays, isNull);
      expect(result.context!.credit.creditLimit, isNull);
      expect(result.context!.postalCode, isNull);
    });

    test('devuelve invalidInput cuando falta identidad', () async {
      final resolver = CommercialContextResolver(
        _FakeCommercialDataAccess(clientAddress: _clientAddress()),
      );

      final missingClient = await resolver.resolve(
        clientCode: '',
        addressCode: 'D001',
      );
      final missingAddress = await resolver.resolve(
        clientCode: 'C001',
        addressCode: '',
      );

      expect(
        missingClient.status,
        CommercialContextResolutionStatus.invalidInput,
      );
      expect(
        missingAddress.status,
        CommercialContextResolutionStatus.invalidInput,
      );
    });

    test('propaga error de DataAccess como resultado tipado', () async {
      final error = CommercialDataAccessException(
        kind: CommercialDataAccessFailureKind.incompatibleDatabase,
        message: 'no such table: CTE_CLIENTE',
      );
      final resolver = CommercialContextResolver(
        _FakeCommercialDataAccess(error: error),
      );

      final result = await resolver.resolve(
        clientCode: 'C001',
        addressCode: 'D001',
      );

      expect(result.status, CommercialContextResolutionStatus.dataAccessError);
      expect(result.dataAccessException, same(error));
      expect(result.failureReason, 'no such table: CTE_CLIENTE');
    });
  });
}

CommercialClientAddress _clientAddress() {
  return const CommercialClientAddress({
    'CTECLI_CODIGO_K': 'C001',
    'CTEDIR_CODIGO_K': 'D001',
    'VTAPRL_CODIGO_K': 'L001',
    'CFGPTF_CODIGO_K': 'P001',
    'CFGPTF_CODIGO_K_PRI': 'PPRI',
    'CFGPTF_CODIGO_KPRE': 'PPRE',
    'CFGPTF_CODIGO_K_PRIPRE': 'PPRIPRE',
    'CFGPTF_CODIGO_KPSUG': 'PSUG',
    'CFGPTF_CODIGO_K_PRIPSUG': 'PPRISUG',
    'CTECAN_CODIGO_K': 'CAN',
    'CTETPO_CODIGO_K': 'TIPO',
    'CTECLI_DIASCREDITO': 15,
    'CTECLI_LIMITECREDI': 2500.5,
    'CTEGPO_DESCUENTO': 'G01',
    'CTECLI_EXENTO': 0,
    'CTECLI_MANEJACARGOS': 1,
    'CTECLI_DSCANTIMP': 1,
    'CTECLI_DESGLOSAIEPS': 0,
    'CTEDIR_IVAFRONTERA': 1,
    'CTEDIR_CP': '22000',
  });
}

CommercialClientAddress _clientAddressWithNulls() {
  return const CommercialClientAddress({
    'CTECLI_CODIGO_K': 'C001',
    'CTEDIR_CODIGO_K': 'D001',
    'VTAPRL_CODIGO_K': null,
    'CFGPTF_CODIGO_K': null,
    'CTECLI_DIASCREDITO': null,
    'CTECLI_LIMITECREDI': null,
    'CTEDIR_CP': null,
  });
}

CommercialTaxRecord _tax(String code, num percentage) {
  return CommercialTaxRecord({
    'CFGIMP_CODIGO_K': code,
    'CFGIMP_TIPO': 'TASA',
    'CFGIMP_PORCENTAJE': percentage,
  });
}

class _FakeCommercialDataAccess implements CommercialDataReader {
  final CommercialClientAddress? clientAddress;
  final List<CommercialTaxRecord> taxes;
  final CommercialDataAccessException? error;

  _FakeCommercialDataAccess({
    this.clientAddress,
    this.taxes = const [],
    this.error,
  });

  @override
  Future<CommercialClientAddress?> getClientAddress({
    required String clientCode,
    required String addressCode,
  }) async {
    final configuredError = error;
    if (configuredError != null) throw configuredError;
    return clientAddress;
  }

  @override
  Future<List<CommercialTaxRecord>> getClientTaxes({
    required String clientCode,
  }) async {
    final configuredError = error;
    if (configuredError != null) throw configuredError;
    return taxes;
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
