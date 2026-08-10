import '../models/commercial_order.dart';
import '../models/commercial_reason.dart';
import '../models/editable_order.dart';
import '../models/promotions/promotion.dart';
import 'commercial_catalog_service.dart';

class CommercialReasonEngine {
  final CommercialCatalogService commercialCatalog;

  const CommercialReasonEngine({required this.commercialCatalog});

  List<CommercialReason> generate(CommercialReasonEngineInput input) {
    final reasons = <CommercialReason>[];
    final order = input.order;

    reasons.addAll(_productReasons(input));
    reasons.addAll(_familyReasons(order));
    reasons.addAll(_promotionReasons(input));
    reasons.addAll(_orderReasons(order));

    reasons.sort((a, b) => b.priority.compareTo(a.priority));

    return List<CommercialReason>.unmodifiable(reasons);
  }

  List<CommercialReason> _productReasons(CommercialReasonEngineInput input) {
    final order = input.order;
    final editableOrder = order.editableOrder;

    if (editableOrder == null) {
      return const [];
    }

    final needsByProductId = {
      for (final need in _estimatedNeeds(input)) need.productId: need,
    };
    final historyByProductId = _historyByProductId(input);
    final reasons = <CommercialReason>[];

    for (final line in editableOrder.lines) {
      final need = needsByProductId[line.productId];
      final historyPieces = historyByProductId[line.productId] ?? 0;

      if (need != null && need.frequency > 0) {
        reasons.add(
          CommercialReason(
            type: CommercialReasonTypes.compraHabitual,
            priority: _priorityFromScore(need.frequency),
            message:
                '${line.productName} se propone porque aparece en el patron '
                'historico de compra del cliente.',
            evidence: {
              'frequency': need.frequency,
              'averageBought': need.averageBought,
              'suggestedQuantity': need.suggestedQuantity,
              'confidence': need.confidence,
              'currentPieces': line.quantityPieces,
            },
            target: _productTarget(line),
          ),
        );
      }

      if (need != null && need.frequency >= 0.7) {
        reasons.add(
          CommercialReason(
            type: CommercialReasonTypes.altaRotacion,
            priority: 80,
            message:
                '${line.productName} tiene una frecuencia alta dentro del '
                'historial disponible.',
            evidence: {
              'frequency': need.frequency,
              'averageBought': need.averageBought,
              'historyPieces': historyPieces,
            },
            target: _productTarget(line),
          ),
        );
      }

      if (need != null && need.frequency > 0 && need.frequency <= 0.25) {
        reasons.add(
          CommercialReason(
            type: CommercialReasonTypes.bajaRotacion,
            priority: 35,
            message:
                '${line.productName} aparece con baja frecuencia; conviene '
                'revisar la cantidad antes de cerrar el pedido.',
            evidence: {
              'frequency': need.frequency,
              'averageBought': need.averageBought,
              'currentPieces': line.quantityPieces,
            },
            target: _productTarget(line),
          ),
        );
      }

      if (historyPieces <= 0 && need != null) {
        reasons.add(
          CommercialReason(
            type: CommercialReasonTypes.productoNuevo,
            priority: 45,
            message:
                '${line.productName} no aparece en el historial recibido, '
                'pero fue incluido por la necesidad comercial disponible.',
            evidence: {
              'historyPieces': historyPieces,
              'suggestedQuantity': need.suggestedQuantity,
              'confidence': need.confidence,
            },
            target: _productTarget(line),
          ),
        );
      }

      final product = commercialCatalog.getProduct(line.productId);
      final pricePerPiece = commercialCatalog.getPricePerPiece(line.productId);

      if (product != null && pricePerPiece != null) {
        reasons.add(
          CommercialReason(
            type: CommercialReasonTypes.beneficioEconomico,
            priority: 50,
            message:
                '${line.productName} aporta un subtotal estimado de '
                '\$${(line.quantityPieces * pricePerPiece).toStringAsFixed(2)}.',
            evidence: {
              'quantityPieces': line.quantityPieces,
              'pricePerPiece': pricePerPiece,
              'pricePerBox': product.pricePerBox,
              'subtotal': line.quantityPieces * pricePerPiece,
            },
            target: _productTarget(line),
          ),
        );
      }
    }

    return reasons;
  }

  List<CommercialReason> _familyReasons(CommercialOrder order) {
    final editableOrder = order.editableOrder;

    if (editableOrder == null) {
      return const [];
    }

    return editableOrder.groups.map((group) {
      return CommercialReason(
        type: CommercialReasonTypes.incrementoSugerido,
        priority: 55,
        message:
            'La familia ${group.profileId} suma ${group.totalPieces} pieza(s) '
            'y respeta el modo de captura ${group.captureMode}.',
        evidence: {
          'profileId': group.profileId,
          'captureMode': group.captureMode,
          'allowAssortment': group.allowAssortment,
          'showFlavors': group.showFlavors,
          'totalPieces': group.totalPieces,
          'productIds': group.productIds,
        },
        target: CommercialReasonTarget(
          type: CommercialReasonTargetType.family,
          familyId: group.profileId,
          label: group.profileId,
        ),
      );
    }).toList();
  }

  List<CommercialReason> _promotionReasons(CommercialReasonEngineInput input) {
    final reasons = <CommercialReason>[];

    for (final opportunity in input.order.promotionOpportunities) {
      final isActiveInOrder = opportunity.missingProducts.isEmpty;

      reasons.add(
        CommercialReason(
          type: isActiveInOrder
              ? CommercialReasonTypes.beneficioEconomico
              : CommercialReasonTypes.oportunidadPromocion,
          priority: isActiveInOrder ? 90 : 75,
          message: opportunity.commercialMessage,
          evidence: {
            'promotionId': opportunity.promotionId,
            'description': opportunity.description,
            'missingProducts': opportunity.missingProducts,
            'potentialBenefit': opportunity.potentialBenefit,
            'activePromotions': input.activePromotions
                .map((promotion) => promotion.id)
                .toList(),
          },
          target: CommercialReasonTarget(
            type: CommercialReasonTargetType.promotion,
            promotionId: opportunity.promotionId,
            label: opportunity.description,
          ),
        ),
      );
    }

    return reasons;
  }

  List<CommercialReason> _orderReasons(CommercialOrder order) {
    final totals = order.totals;

    if (totals == null) {
      return const [];
    }

    return [
      CommercialReason(
        type: CommercialReasonTypes.beneficioEconomico,
        priority: 60,
        message:
            'El pedido concentra ${totals.totalPieces} pieza(s), con un '
            'subtotal estimado de \$${totals.grossSubtotal.toStringAsFixed(2)}.',
        evidence: {
          'totalPieces': totals.totalPieces,
          'totalBoxesEquivalent': totals.totalBoxesEquivalent,
          'grossSubtotal': totals.grossSubtotal,
          'discountTotal': totals.discountTotal,
          'netSubtotal': totals.netSubtotal,
          'promotionBenefitTotal': totals.promotionBenefitTotal,
        },
        target: CommercialReasonTarget(
          type: CommercialReasonTargetType.order,
          orderId: order.orderId,
          label: order.orderId ?? 'pedido_comercial',
        ),
      ),
    ];
  }

  List<CommercialOrderNeedEstimate> _estimatedNeeds(
    CommercialReasonEngineInput input,
  ) {
    return input.estimatedNeeds ??
        input.order.input?.estimatedNeeds ??
        const [];
  }

  Map<int, int> _historyByProductId(CommercialReasonEngineInput input) {
    final history =
        input.purchaseHistory ?? input.order.input?.purchaseHistory ?? const [];
    final grouped = <int, int>{};

    for (final entry in history) {
      grouped[entry.productId] =
          (grouped[entry.productId] ?? 0) + entry.quantityPieces;
    }

    return grouped;
  }

  CommercialReasonTarget _productTarget(EditableOrderLine line) {
    return CommercialReasonTarget(
      type: CommercialReasonTargetType.product,
      productId: line.productId,
      label: line.productName,
    );
  }

  int _priorityFromScore(double score) {
    final priority = (score * 100).round();

    if (priority < 1) {
      return 1;
    }

    if (priority > 100) {
      return 100;
    }

    return priority;
  }
}

class CommercialReasonEngineInput {
  final CommercialOrder order;
  final List<CommercialOrderPurchaseHistoryEntry>? purchaseHistory;
  final List<CommercialOrderNeedEstimate>? estimatedNeeds;
  final List<Promotion> activePromotions;
  final Map<String, Object?> commercialData;

  const CommercialReasonEngineInput({
    required this.order,
    this.purchaseHistory,
    this.estimatedNeeds,
    this.activePromotions = const [],
    this.commercialData = const {},
  });
}
