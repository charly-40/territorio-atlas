import '../services/commercial_context_resolver.dart';
import '../services/commercial_data_access.dart';
import '../services/price_engine.dart';
import '../services/quantity_and_unit_engine.dart';

enum PersistenceState { draft, saving, saved, failed }

class PersistedOrderIdentity {
  final String orderSeries;
  final int orderFolio;
  final int visitFolio;
  final int orderState;

  const PersistedOrderIdentity({
    required this.orderSeries,
    required this.orderFolio,
    required this.visitFolio,
    required this.orderState,
  });
}

class OrderDraftHeader {
  final String clientCode;
  final String addressCode;
  final String? priceListCode;
  final String? portfolioCode;
  final DateTime openedAt;
  final DateTime operationDate;
  final DateTime deliveryDate;
  final int? sessionId;
  final int? atlasClientId;
  final int? route;
  final int? frequency;
  final PersistedOrderIdentity? persistedOrder;

  const OrderDraftHeader({
    required this.clientCode,
    required this.addressCode,
    required this.priceListCode,
    required this.portfolioCode,
    required this.openedAt,
    required this.operationDate,
    required this.deliveryDate,
    required this.sessionId,
    required this.atlasClientId,
    required this.route,
    required this.frequency,
    this.persistedOrder,
  });

  bool get isEditingPersistedOrder => persistedOrder != null;
}

class OrderDraftLine {
  final String productCode;
  final String baseProductCode;
  final String? variantCode;
  final String productName;
  final String unitCode;
  final num unitQuantity;
  final int pieceQuantity;
  final num multiplier;
  final bool isBaseUnit;
  final num piecesPerUnit;
  final num minimumSaleUnit;
  final Map<String, Object?> productFields;
  final String? comboFolio;

  const OrderDraftLine({
    required this.productCode,
    required this.baseProductCode,
    required this.variantCode,
    required this.productName,
    required this.unitCode,
    required this.unitQuantity,
    required this.pieceQuantity,
    required this.multiplier,
    required this.isBaseUnit,
    required this.piecesPerUnit,
    required this.minimumSaleUnit,
    required this.productFields,
    this.comboFolio,
  });

  OrderDraftLine copyWith({
    String? unitCode,
    num? unitQuantity,
    int? pieceQuantity,
    num? multiplier,
    bool? isBaseUnit,
    num? piecesPerUnit,
    num? minimumSaleUnit,
    Object? comboFolio = _unchanged,
  }) {
    return OrderDraftLine(
      productCode: productCode,
      baseProductCode: baseProductCode,
      variantCode: variantCode,
      productName: productName,
      unitCode: unitCode ?? this.unitCode,
      unitQuantity: unitQuantity ?? this.unitQuantity,
      pieceQuantity: pieceQuantity ?? this.pieceQuantity,
      multiplier: multiplier ?? this.multiplier,
      isBaseUnit: isBaseUnit ?? this.isBaseUnit,
      piecesPerUnit: piecesPerUnit ?? this.piecesPerUnit,
      minimumSaleUnit: minimumSaleUnit ?? this.minimumSaleUnit,
      productFields: productFields,
      comboFolio: identical(comboFolio, _unchanged)
          ? this.comboFolio
          : normalizeComboFolio(comboFolio),
    );
  }

  String get commercialIdentityKey {
    return [
      baseProductCode.trim(),
      productCode.trim(),
      unitCode.trim(),
      normalizedComboFolio,
    ].join('|');
  }

  String get normalizedComboFolio => normalizeComboFolio(comboFolio) ?? '';

  bool hasSameCommercialIdentity(OrderDraftLine other) {
    return productCode == other.productCode &&
        baseProductCode == other.baseProductCode &&
        unitCode == other.unitCode &&
        normalizedComboFolio == other.normalizedComboFolio;
  }

  static String? normalizeComboFolio(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }
}

const Object _unchanged = Object();

class OrderDraft {
  final OrderDraftHeader header;
  final List<OrderDraftLine> lines;

  const OrderDraft({required this.header, required this.lines});

  OrderDraft copyWith({OrderDraftHeader? header, List<OrderDraftLine>? lines}) {
    return OrderDraft(
      header: header ?? this.header,
      lines: List<OrderDraftLine>.unmodifiable(lines ?? this.lines),
    );
  }
}

class CommercialState {
  final CommercialContext context;
  final DiscountState discounts;
  final PromotionState promotions;
  final ComboState combos;
  final TaxState taxes;

  const CommercialState({
    required this.context,
    required this.discounts,
    required this.promotions,
    required this.combos,
    required this.taxes,
  });
}

class DiscountState {
  final List<Map<String, Object?>> sourceRows;
  final num totalDiscount;
  final List<String> notes;

  const DiscountState({
    required this.sourceRows,
    required this.totalDiscount,
    required this.notes,
  });
}

class PromotionState {
  final List<Map<String, Object?>> sourceRows;
  final List<String> appliedPromotionFolios;
  final List<String> notes;

  const PromotionState({
    required this.sourceRows,
    required this.appliedPromotionFolios,
    required this.notes,
  });
}

class ComboState {
  final List<Map<String, Object?>> sourceRows;
  final Map<String, int> comboTimesByFolio;
  final Map<String, ComboLineApplication> applicationsByLineKey;
  final Map<String, String> invalidReasonsByFolio;
  final List<ComboValidationError> blockingErrors;
  final List<String> notes;

  const ComboState({
    required this.sourceRows,
    required this.comboTimesByFolio,
    this.applicationsByLineKey = const {},
    this.invalidReasonsByFolio = const {},
    this.blockingErrors = const [],
    required this.notes,
  });

  bool get hasBlockingErrors => blockingErrors.isNotEmpty;

  int timesFor(String? folio) {
    if (folio == null || folio.trim().isEmpty) return 0;
    return comboTimesByFolio[folio.trim()] ?? 0;
  }

  ComboLineApplication? applicationFor(OrderDraftLine line) {
    return applicationsByLineKey[line.commercialIdentityKey];
  }

  String? invalidReasonFor(String? folio) {
    final normalized = OrderDraftLine.normalizeComboFolio(folio);
    if (normalized == null) return null;
    return invalidReasonsByFolio[normalized];
  }
}

class ComboLineApplication {
  final String folio;
  final num effectiveUnitPrice;
  final int comboTimes;
  final num appliedPieces;
  final num? configuredUnitQuantity;

  const ComboLineApplication({
    required this.folio,
    required this.effectiveUnitPrice,
    required this.comboTimes,
    this.appliedPieces = 0,
    this.configuredUnitQuantity,
  });
}

enum ComboValidationErrorKind {
  missingDefinition,
  unsupportedDefinition,
  blockedProduct,
  range,
  missingRequirement,
  incompleteCycle,
  invalidPrice,
}

class ComboValidationError {
  final String folio;
  final ComboValidationErrorKind kind;
  final String message;

  const ComboValidationError({
    required this.folio,
    required this.kind,
    required this.message,
  });
}

class TaxState {
  final List<CommercialTaxRecord> sourceTaxes;
  final num totalTax;
  final List<String> notes;

  const TaxState({
    required this.sourceTaxes,
    required this.totalTax,
    required this.notes,
  });
}

class CalculatedOrderLine {
  final int rowNumber;
  final OrderDraftLine draftLine;
  final OrderQuantity quantity;
  final LinePrice price;
  final num grossTotal;
  final num discountTotal;
  final num taxTotal;
  final num netTotal;
  final String? comboFolio;
  final int comboTimes;
  final num? comboConfiguredUnitQuantity;
  final String saleType;

  const CalculatedOrderLine({
    required this.rowNumber,
    required this.draftLine,
    required this.quantity,
    required this.price,
    required this.grossTotal,
    required this.discountTotal,
    required this.taxTotal,
    required this.netTotal,
    required this.comboFolio,
    required this.comboTimes,
    this.comboConfiguredUnitQuantity,
    required this.saleType,
  });
}

class OrderTotals {
  final num subtotal;
  final num discounts;
  final num taxes;
  final num total;
  final int totalLines;

  const OrderTotals({
    required this.subtotal,
    required this.discounts,
    required this.taxes,
    required this.total,
    required this.totalLines,
  });
}

class CalculatedOrder {
  final OrderDraft draft;
  final CommercialState commercialState;
  final List<CalculatedOrderLine> lines;
  final OrderTotals totals;
  final List<String> validationMessages;

  const CalculatedOrder({
    required this.draft,
    required this.commercialState,
    required this.lines,
    required this.totals,
    required this.validationMessages,
  });

  bool get isValid => validationMessages.isEmpty && lines.isNotEmpty;
}
