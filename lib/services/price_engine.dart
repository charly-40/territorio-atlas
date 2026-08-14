import 'commercial_data_access.dart';

enum PriceResolutionStatus {
  resolved,
  invalidInput,
  priceNotFound,
  dataAccessError,
}

class PriceEngineInput {
  final String productCode;
  final String unitCode;
  final String priceListCode;
  final String deliveryDate;
  final CommercialMultipleRecord? multiple;

  const PriceEngineInput({
    required this.productCode,
    required this.unitCode,
    required this.priceListCode,
    required this.deliveryDate,
    this.multiple,
  });
}

class PriceResolutionResult {
  final PriceResolutionStatus status;
  final LinePrice? price;
  final String? failureReason;
  final CommercialDataAccessException? dataAccessException;

  const PriceResolutionResult._({
    required this.status,
    required this.price,
    required this.failureReason,
    required this.dataAccessException,
  });

  factory PriceResolutionResult.resolved(LinePrice price) {
    return PriceResolutionResult._(
      status: PriceResolutionStatus.resolved,
      price: price,
      failureReason: null,
      dataAccessException: null,
    );
  }

  factory PriceResolutionResult.invalidInput(String reason) {
    return PriceResolutionResult._(
      status: PriceResolutionStatus.invalidInput,
      price: null,
      failureReason: reason,
      dataAccessException: null,
    );
  }

  factory PriceResolutionResult.priceNotFound({
    required String priceListCode,
    required String productCode,
    required String unitCode,
    required String deliveryDate,
  }) {
    return PriceResolutionResult._(
      status: PriceResolutionStatus.priceNotFound,
      price: null,
      failureReason:
          'No se encontro precio vigente para lista $priceListCode, producto $productCode, unidad $unitCode y fecha $deliveryDate.',
      dataAccessException: null,
    );
  }

  factory PriceResolutionResult.dataAccessError(
    CommercialDataAccessException error,
  ) {
    return PriceResolutionResult._(
      status: PriceResolutionStatus.dataAccessError,
      price: null,
      failureReason: error.message,
      dataAccessException: error,
    );
  }

  bool get isResolved => status == PriceResolutionStatus.resolved;
}

class LinePrice {
  final String productCode;
  final String unitCode;
  final String priceListCode;
  final num listPrice;
  final String? startDate;
  final String? endDate;
  final Object? aiDiListFlag;
  final CommercialMultipleRecord? multiple;
  final CommercialPriceRecord sourcePrice;

  const LinePrice({
    required this.productCode,
    required this.unitCode,
    required this.priceListCode,
    required this.listPrice,
    required this.startDate,
    required this.endDate,
    required this.aiDiListFlag,
    required this.multiple,
    required this.sourcePrice,
  });

  bool get priceIncludesTaxes => aiDiListFlag?.toString() == '1';
}

class PriceEngine {
  final CommercialDataReader _dataAccess;

  const PriceEngine(this._dataAccess);

  Future<PriceResolutionResult> resolve(PriceEngineInput input) async {
    final productCode = input.productCode.trim();
    final unitCode = input.unitCode.trim();
    final priceListCode = input.priceListCode.trim();
    final deliveryDate = input.deliveryDate.trim();

    if (productCode.isEmpty) {
      return PriceResolutionResult.invalidInput(
        'PRODUC_CODIGO_K es obligatorio.',
      );
    }
    if (unitCode.isEmpty) {
      return PriceResolutionResult.invalidInput(
        'PROUND_CODIGO_K es obligatorio.',
      );
    }
    if (priceListCode.isEmpty) {
      return PriceResolutionResult.invalidInput(
        'VTAPRL_CODIGO_K es obligatorio.',
      );
    }
    if (deliveryDate.isEmpty) {
      return PriceResolutionResult.invalidInput(
        'La fecha de entrega es obligatoria para resolver precio.',
      );
    }

    try {
      final price = await _dataAccess.getPrice(
        priceListCode: priceListCode,
        productCode: productCode,
        unitCode: unitCode,
        deliveryDate: deliveryDate,
      );
      if (price == null) {
        return PriceResolutionResult.priceNotFound(
          priceListCode: priceListCode,
          productCode: productCode,
          unitCode: unitCode,
          deliveryDate: deliveryDate,
        );
      }

      final listPrice = price.price;
      if (listPrice == null) {
        return PriceResolutionResult.invalidInput(
          'VTAPRE_PRECIO no esta disponible para el precio encontrado.',
        );
      }

      return PriceResolutionResult.resolved(
        LinePrice(
          productCode: productCode,
          unitCode: unitCode,
          priceListCode: priceListCode,
          listPrice: listPrice,
          startDate: price.startDate,
          endDate: price.endDate,
          aiDiListFlag: price.aiDiListFlag,
          multiple: input.multiple,
          sourcePrice: price,
        ),
      );
    } on CommercialDataAccessException catch (error) {
      return PriceResolutionResult.dataAccessError(error);
    }
  }
}
