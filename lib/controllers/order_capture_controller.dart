import '../models/order_capture.dart';
import '../models/visit_context.dart';
import '../services/commercial_context_resolver.dart';
import '../services/commercial_data_access.dart';
import '../services/commercial_evaluator.dart';
import '../services/order_delivery_observation_service.dart';
import '../services/order_persistence_gateway.dart';
import '../services/product_availability_resolver.dart';
import '../services/product_code_normalizer.dart';
import '../services/visit_registration_service.dart';

class OrderCaptureSaveResult {
  final PersistedOrderReference reference;

  const OrderCaptureSaveResult(this.reference);
}

class OrderCaptureController {
  final VisitContext visitContext;
  final Map<String, dynamic> client;
  final CommercialContext commercialContext;
  final CommercialDataReader dataAccess;
  final OrderPersistenceGateway persistenceGateway;
  final OrderDeliveryObservationService deliveryObservationService;
  final VisitRegistrationService visitRegistrationService;
  final ProductCodeNormalizer productCodeNormalizer;
  OrderDraft _draft;
  CalculatedOrder? _calculatedOrder;
  PersistenceState _persistenceState = PersistenceState.draft;

  OrderCaptureController({
    required this.visitContext,
    required this.client,
    required this.commercialContext,
    required this.dataAccess,
    required this.persistenceGateway,
    required OrderDraft draft,
    OrderDeliveryObservationService? deliveryObservationService,
    VisitRegistrationService? visitRegistrationService,
    ProductCodeNormalizer productCodeNormalizer = const ProductCodeNormalizer(),
  }) : _draft = draft,
       deliveryObservationService =
           deliveryObservationService ?? OrderDeliveryObservationService(),
       visitRegistrationService =
           visitRegistrationService ?? VisitRegistrationService(),
       productCodeNormalizer = productCodeNormalizer;

  OrderDraft get draft => _draft;
  CalculatedOrder? get calculatedOrder => _calculatedOrder;
  PersistenceState get persistenceState => _persistenceState;

  Future<CalculatedOrder> recalculate() async {
    final calculated = await CommercialEvaluator(
      dataAccess,
    ).evaluate(draft: _draft, context: commercialContext);
    _calculatedOrder = calculated;
    return calculated;
  }

  Future<void> addOrIncrementProduct(
    AvailableProduct product, {
    String? comboFolio,
  }) async {
    final unit = _defaultUnit(product);
    if (unit == null) return;
    final normalized = productCodeNormalizer.normalize(product.productCode);
    final normalizedComboFolio = OrderDraftLine.normalizeComboFolio(comboFolio);
    final existingIndex = _draft.lines.indexWhere((line) {
      return line.productCode == normalized.originalCode &&
          line.baseProductCode == normalized.baseCode &&
          line.unitCode == (unit.unitCode?.trim() ?? '') &&
          line.normalizedComboFolio == (normalizedComboFolio ?? '');
    });
    final lines = [..._draft.lines];

    if (existingIndex >= 0) {
      final line = lines[existingIndex];
      lines[existingIndex] = line.copyWith(unitQuantity: line.unitQuantity + 1);
    } else {
      lines.add(
        OrderDraftLine(
          productCode: normalized.originalCode,
          baseProductCode: normalized.baseCode,
          variantCode: normalized.variantCode,
          productName: _productName(product.productFields),
          unitCode: unit.unitCode?.trim() ?? '',
          unitQuantity: 1,
          pieceQuantity: 0,
          multiplier: unit.multiplier ?? 1,
          isBaseUnit: _isBaseUnit(product, unit),
          piecesPerUnit: unit.piecesPerUnit ?? 1,
          minimumSaleUnit: 1,
          productFields: product.productFields,
          comboFolio: normalizedComboFolio,
        ),
      );
    }

    _draft = _draft.copyWith(lines: lines);
    await recalculate();
  }

  Future<void> incrementUnit(OrderDraftLine line) async {
    _replaceLine(line.copyWith(unitQuantity: line.unitQuantity + 1));
    await recalculate();
  }

  Future<void> incrementPieces(OrderDraftLine line) async {
    _replaceLine(
      _normalizePieces(line.copyWith(pieceQuantity: line.pieceQuantity + 1)),
    );
    await recalculate();
  }

  Future<void> changeUnit({
    required OrderDraftLine line,
    required AvailableProduct product,
    required String unitCode,
  }) async {
    final selected = product.multiples.firstWhere(
      (multiple) => (multiple.unitCode?.trim() ?? '') == unitCode.trim(),
      orElse: () => product.multiples.first,
    );
    _replaceLine(
      line.copyWith(
        unitCode: selected.unitCode?.trim() ?? line.unitCode,
        multiplier: selected.multiplier ?? line.multiplier,
        isBaseUnit: _isBaseUnit(product, selected),
        piecesPerUnit: selected.piecesPerUnit ?? line.piecesPerUnit,
      ),
    );
    await recalculate();
  }

  Future<void> decrementUnit(OrderDraftLine line) async {
    final next = line.unitQuantity - 1;
    if (next <= 0 && line.pieceQuantity <= 0) {
      _removeLine(line);
    } else {
      _replaceLine(line.copyWith(unitQuantity: next < 0 ? 0 : next));
    }
    await recalculate();
  }

  Future<void> decrementPieces(OrderDraftLine line) async {
    final next = line.pieceQuantity - 1;
    if (line.unitQuantity <= 0 && next <= 0) {
      _removeLine(line);
    } else {
      _replaceLine(line.copyWith(pieceQuantity: next < 0 ? 0 : next));
    }
    await recalculate();
  }

  Future<void> removeLine(OrderDraftLine line) async {
    _removeLine(line);
    await recalculate();
  }

  Future<OrderCaptureSaveResult> save({String deliveryObservation = ''}) async {
    if (_persistenceState == PersistenceState.saved) {
      throw const OrderPersistenceException('El pedido ya fue registrado.');
    }
    if (_persistenceState == PersistenceState.saving) {
      throw const OrderPersistenceException('El pedido ya se esta guardando.');
    }
    _validateClient();
    if (_draft.lines.isEmpty) {
      throw const OrderPersistenceException('El pedido no contiene lineas.');
    }

    _persistenceState = PersistenceState.saving;
    try {
      final calculated = await recalculate();
      if (!calculated.isValid) {
        throw OrderPersistenceException(
          'Resultado comercial invalido: ${calculated.validationMessages.join('; ')}',
        );
      }
      final reference = await persistenceGateway.save(calculated);
      await deliveryObservationService.saveObservation(
        reference: reference,
        clientCode: _draft.header.clientCode,
        addressCode: _draft.header.addressCode,
        route: _draft.header.route,
        frequency: _draft.header.frequency,
        observation: deliveryObservation,
      );
      _persistenceState = PersistenceState.saved;
      try {
        await _markAtlasVisit();
      } catch (_) {
        // El pedido ya quedo persistido en FROID; no reabrir el INSERT.
      }
      return OrderCaptureSaveResult(reference);
    } catch (_) {
      _persistenceState = PersistenceState.failed;
      rethrow;
    }
  }

  void _validateClient() {
    if (_draft.header.clientCode.trim().isEmpty) {
      throw const OrderPersistenceException('CTECLI_CODIGO_K es obligatorio.');
    }
    if (_draft.header.addressCode.trim().isEmpty) {
      throw const OrderPersistenceException('CTEDIR_CODIGO_K es obligatorio.');
    }
  }

  Future<void> _markAtlasVisit() async {
    final clientId = visitContext.customerId;
    final frequency = visitContext.frequency;
    if (clientId == null || frequency == null) return;

    await visitRegistrationService.registerVisit(
      clientId: clientId,
      frequency: frequency,
      visitedToday: const [],
      sessionId: visitContext.sessionId,
    );
  }

  OrderDraftLine _normalizePieces(OrderDraftLine line) {
    final piecesPerUnit = line.piecesPerUnit.toInt();
    if (piecesPerUnit <= 0 || line.pieceQuantity < piecesPerUnit) {
      return line;
    }

    final extraUnits = line.pieceQuantity ~/ piecesPerUnit;
    final remainingPieces = line.pieceQuantity % piecesPerUnit;
    return line.copyWith(
      unitQuantity: line.unitQuantity + extraUnits,
      pieceQuantity: remainingPieces,
    );
  }

  void _replaceLine(OrderDraftLine updated) {
    _draft = _draft.copyWith(
      lines: _draft.lines
          .map((line) {
            return identical(line, updated) ||
                    line.hasSameCommercialIdentity(updated)
                ? updated
                : line;
          })
          .toList(growable: false),
    );
  }

  void _removeLine(OrderDraftLine target) {
    _draft = _draft.copyWith(
      lines: _draft.lines.where((line) => !identical(line, target)).toList(),
    );
  }

  CommercialMultipleRecord? _defaultUnit(AvailableProduct product) {
    if (product.multiples.isEmpty) return null;
    return product.multiples.first;
  }

  bool _isBaseUnit(
    AvailableProduct product,
    CommercialMultipleRecord multiple,
  ) {
    final multiplier = multiple.multiplier ?? 1;
    return multiplier == 1 || product.multiples.length == 1;
  }

  String _productName(Map<String, Object?> fields) {
    const candidates = [
      'PRODUC_DESCRIPCION',
      'PRODUC_DESCRIP',
      'PRODUC_NOMBRE',
      'PRODUC_DESCCORTA',
      'PRODUC_DESCRIPCION_LARGA',
    ];
    for (final key in candidates) {
      final value = fields[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) return value;
    }
    return 'Descripcion no disponible';
  }
}
