import 'commercial_data_access.dart';

enum CommercialContextResolutionStatus {
  resolved,
  invalidInput,
  notFound,
  dataAccessError,
}

class CommercialContextResolutionResult {
  final CommercialContextResolutionStatus status;
  final CommercialContext? context;
  final String? failureReason;
  final CommercialDataAccessException? dataAccessException;

  const CommercialContextResolutionResult._({
    required this.status,
    required this.context,
    required this.failureReason,
    required this.dataAccessException,
  });

  factory CommercialContextResolutionResult.resolved(
    CommercialContext context,
  ) {
    return CommercialContextResolutionResult._(
      status: CommercialContextResolutionStatus.resolved,
      context: context,
      failureReason: null,
      dataAccessException: null,
    );
  }

  factory CommercialContextResolutionResult.invalidInput(String reason) {
    return CommercialContextResolutionResult._(
      status: CommercialContextResolutionStatus.invalidInput,
      context: null,
      failureReason: reason,
      dataAccessException: null,
    );
  }

  factory CommercialContextResolutionResult.notFound({
    required String clientCode,
    required String addressCode,
  }) {
    return CommercialContextResolutionResult._(
      status: CommercialContextResolutionStatus.notFound,
      context: null,
      failureReason:
          'No se encontro CTE_CLIENTE para $clientCode / $addressCode.',
      dataAccessException: null,
    );
  }

  factory CommercialContextResolutionResult.dataAccessError(
    CommercialDataAccessException error,
  ) {
    return CommercialContextResolutionResult._(
      status: CommercialContextResolutionStatus.dataAccessError,
      context: null,
      failureReason: error.message,
      dataAccessException: error,
    );
  }

  bool get isResolved => status == CommercialContextResolutionStatus.resolved;
}

class CommercialPortfolioContext {
  final String? standardPortfolioCode;
  final String? priorityPortfolioCode;
  final String? presalePortfolioCode;
  final String? priorityPresalePortfolioCode;
  final String? suggestedPortfolioCode;
  final String? prioritySuggestedPortfolioCode;

  const CommercialPortfolioContext({
    required this.standardPortfolioCode,
    required this.priorityPortfolioCode,
    required this.presalePortfolioCode,
    required this.priorityPresalePortfolioCode,
    required this.suggestedPortfolioCode,
    required this.prioritySuggestedPortfolioCode,
  });
}

class CommercialCreditContext {
  final num? creditDays;
  final num? creditLimit;

  const CommercialCreditContext({
    required this.creditDays,
    required this.creditLimit,
  });
}

class CommercialFlagsContext {
  final Object? taxExemptFlag;
  final Object? managesChargesFlag;
  final Object? discountsBeforeTaxesFlag;
  final Object? iepsBreakdownFlag;

  const CommercialFlagsContext({
    required this.taxExemptFlag,
    required this.managesChargesFlag,
    required this.discountsBeforeTaxesFlag,
    required this.iepsBreakdownFlag,
  });
}

class CommercialContext {
  final String clientCode;
  final String addressCode;
  final String? priceListCode;
  final CommercialPortfolioContext portfolios;
  final String? channelCode;
  final String? clientTypeCode;
  final String? discountGroup;
  final CommercialCreditContext credit;
  final CommercialFlagsContext flags;
  final Object? borderIvaFlag;
  final String? postalCode;
  final List<CommercialTaxRecord> taxes;
  final Map<String, Object?> rawClientAddressFields;

  const CommercialContext({
    required this.clientCode,
    required this.addressCode,
    required this.priceListCode,
    required this.portfolios,
    required this.channelCode,
    required this.clientTypeCode,
    required this.discountGroup,
    required this.credit,
    required this.flags,
    required this.borderIvaFlag,
    required this.postalCode,
    required this.taxes,
    required this.rawClientAddressFields,
  });

  bool get hasTaxes => taxes.isNotEmpty;
}

class CommercialContextResolver {
  final CommercialDataReader _dataAccess;

  const CommercialContextResolver(this._dataAccess);

  Future<CommercialContextResolutionResult> resolve({
    required String clientCode,
    required String addressCode,
  }) async {
    final normalizedClientCode = clientCode.trim();
    final normalizedAddressCode = addressCode.trim();

    if (normalizedClientCode.isEmpty) {
      return CommercialContextResolutionResult.invalidInput(
        'CTECLI_CODIGO_K es obligatorio.',
      );
    }
    if (normalizedAddressCode.isEmpty) {
      return CommercialContextResolutionResult.invalidInput(
        'CTEDIR_CODIGO_K es obligatorio.',
      );
    }

    try {
      final clientAddress = await _dataAccess.getClientAddress(
        clientCode: normalizedClientCode,
        addressCode: normalizedAddressCode,
      );
      if (clientAddress == null) {
        return CommercialContextResolutionResult.notFound(
          clientCode: normalizedClientCode,
          addressCode: normalizedAddressCode,
        );
      }

      final taxes = await _dataAccess.getClientTaxes(
        clientCode: normalizedClientCode,
      );

      return CommercialContextResolutionResult.resolved(
        CommercialContext(
          clientCode: normalizedClientCode,
          addressCode: normalizedAddressCode,
          priceListCode: clientAddress.priceListCode,
          portfolios: CommercialPortfolioContext(
            standardPortfolioCode: clientAddress.portfolioCode,
            priorityPortfolioCode: clientAddress.priorityPortfolioCode,
            presalePortfolioCode: clientAddress.presalePortfolioCode,
            priorityPresalePortfolioCode:
                clientAddress.priorityPresalePortfolioCode,
            suggestedPortfolioCode: clientAddress.suggestedPortfolioCode,
            prioritySuggestedPortfolioCode:
                clientAddress.prioritySuggestedPortfolioCode,
          ),
          channelCode: clientAddress.channelCode,
          clientTypeCode: clientAddress.clientTypeCode,
          discountGroup: clientAddress.discountGroup,
          credit: CommercialCreditContext(
            creditDays: clientAddress.creditDays,
            creditLimit: clientAddress.creditLimit,
          ),
          flags: CommercialFlagsContext(
            taxExemptFlag: clientAddress.taxExemptFlag,
            managesChargesFlag: clientAddress.managesChargesFlag,
            discountsBeforeTaxesFlag: clientAddress.discountsBeforeTaxesFlag,
            iepsBreakdownFlag: clientAddress.iepsBreakdownFlag,
          ),
          borderIvaFlag: clientAddress.borderIvaFlag,
          postalCode: clientAddress.postalCode,
          taxes: List<CommercialTaxRecord>.unmodifiable(taxes),
          rawClientAddressFields: clientAddress.fields,
        ),
      );
    } on CommercialDataAccessException catch (error) {
      return CommercialContextResolutionResult.dataAccessError(error);
    }
  }
}
