enum QuantityAndUnitStatus {
  resolved,
  invalidInput,
  invalidPiecesForNonBaseUnit,
  unsupportedFractionRule,
}

class QuantityAndUnitInput {
  final String productCode;
  final String unitCode;
  final num capturedUnitQuantity;
  final int capturedPieces;
  final num multiplier;
  final bool isBaseUnit;
  final num piecesPerUnit;
  final num minimumSaleUnit;
  final bool usesWeightOrFractionRule;

  const QuantityAndUnitInput({
    required this.productCode,
    required this.unitCode,
    required this.capturedUnitQuantity,
    required this.capturedPieces,
    required this.multiplier,
    required this.isBaseUnit,
    required this.piecesPerUnit,
    required this.minimumSaleUnit,
    this.usesWeightOrFractionRule = false,
  });
}

class QuantityAndUnitResult {
  final QuantityAndUnitStatus status;
  final OrderQuantity? quantity;
  final String? failureReason;

  const QuantityAndUnitResult._({
    required this.status,
    required this.quantity,
    required this.failureReason,
  });

  factory QuantityAndUnitResult.resolved(OrderQuantity quantity) {
    return QuantityAndUnitResult._(
      status: QuantityAndUnitStatus.resolved,
      quantity: quantity,
      failureReason: null,
    );
  }

  factory QuantityAndUnitResult.invalidInput(String reason) {
    return QuantityAndUnitResult._(
      status: QuantityAndUnitStatus.invalidInput,
      quantity: null,
      failureReason: reason,
    );
  }

  factory QuantityAndUnitResult.invalidPiecesForNonBaseUnit() {
    return const QuantityAndUnitResult._(
      status: QuantityAndUnitStatus.invalidPiecesForNonBaseUnit,
      quantity: null,
      failureReason:
          'FROID no permite piezas manuales en una unidad que no sea base.',
    );
  }

  factory QuantityAndUnitResult.unsupportedFractionRule() {
    return const QuantityAndUnitResult._(
      status: QuantityAndUnitStatus.unsupportedFractionRule,
      quantity: null,
      failureReason:
          'La rama de peso/fraccion no se implementa hasta cerrar su mapeo completo.',
    );
  }

  bool get isResolved => status == QuantityAndUnitStatus.resolved;
}

class OrderQuantity {
  final String productCode;
  final String unitCode;
  final num capturedUnitQuantity;
  final int capturedPieces;
  final num multiplier;
  final bool isBaseUnit;
  final num piecesPerUnit;
  final num minimumSaleUnit;
  final num baseUnitQuantity;
  final num unitTotalQuantity;
  final num saleUnitQuantity;
  final num effectiveQuantity;

  const OrderQuantity({
    required this.productCode,
    required this.unitCode,
    required this.capturedUnitQuantity,
    required this.capturedPieces,
    required this.multiplier,
    required this.isBaseUnit,
    required this.piecesPerUnit,
    required this.minimumSaleUnit,
    required this.baseUnitQuantity,
    required this.unitTotalQuantity,
    required this.saleUnitQuantity,
    required this.effectiveQuantity,
  });
}

class QuantityAndUnitEngine {
  const QuantityAndUnitEngine();

  QuantityAndUnitResult resolve(QuantityAndUnitInput input) {
    final productCode = input.productCode.trim();
    final unitCode = input.unitCode.trim();

    if (productCode.isEmpty) {
      return QuantityAndUnitResult.invalidInput(
        'PRODUC_CODIGO_K es obligatorio.',
      );
    }
    if (unitCode.isEmpty) {
      return QuantityAndUnitResult.invalidInput(
        'PROUND_CODIGO_K es obligatorio.',
      );
    }
    if (input.capturedUnitQuantity < 0) {
      return QuantityAndUnitResult.invalidInput(
        'La cantidad capturada en unidad no puede ser negativa.',
      );
    }
    if (input.capturedPieces < 0) {
      return QuantityAndUnitResult.invalidInput(
        'La cantidad capturada en piezas no puede ser negativa.',
      );
    }
    if (input.multiplier <= 0) {
      return QuantityAndUnitResult.invalidInput(
        'PROMUL_MULTIPLICA debe ser mayor que cero.',
      );
    }
    if (input.piecesPerUnit <= 0) {
      return QuantityAndUnitResult.invalidInput(
        'PRODUC_PZAXUND debe ser mayor que cero.',
      );
    }
    if (input.minimumSaleUnit <= 0) {
      return QuantityAndUnitResult.invalidInput(
        'La unidad minima de venta debe ser mayor que cero.',
      );
    }
    if (input.usesWeightOrFractionRule) {
      return QuantityAndUnitResult.unsupportedFractionRule();
    }
    if (!input.isBaseUnit && input.capturedPieces > 0) {
      return QuantityAndUnitResult.invalidPiecesForNonBaseUnit();
    }

    final baseUnitQuantity = input.isBaseUnit
        ? input.capturedUnitQuantity * input.multiplier * input.minimumSaleUnit
        : input.capturedUnitQuantity * input.multiplier;

    final unitTotalQuantity = input.isBaseUnit
        ? input.capturedUnitQuantity * input.minimumSaleUnit
        : input.capturedUnitQuantity * input.multiplier;

    final saleUnitQuantity = input.isBaseUnit
        ? input.capturedUnitQuantity * input.minimumSaleUnit
        : input.capturedUnitQuantity;

    final effectiveQuantity = input.isBaseUnit
        ? unitTotalQuantity + (input.capturedPieces / input.piecesPerUnit)
        : unitTotalQuantity;

    return QuantityAndUnitResult.resolved(
      OrderQuantity(
        productCode: productCode,
        unitCode: unitCode,
        capturedUnitQuantity: input.capturedUnitQuantity,
        capturedPieces: input.capturedPieces,
        multiplier: input.multiplier,
        isBaseUnit: input.isBaseUnit,
        piecesPerUnit: input.piecesPerUnit,
        minimumSaleUnit: input.minimumSaleUnit,
        baseUnitQuantity: baseUnitQuantity,
        unitTotalQuantity: unitTotalQuantity,
        saleUnitQuantity: saleUnitQuantity,
        effectiveQuantity: effectiveQuantity,
      ),
    );
  }
}
