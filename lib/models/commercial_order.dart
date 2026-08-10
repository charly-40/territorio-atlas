import 'editable_order.dart';
import 'order_validation_result.dart';
import 'promotions/promotion.dart';
import 'promotions/promotion_opportunity.dart';

class CommercialOrder {
  final String? orderId;
  final String? customerId;
  final CommercialOrderInput? input;
  final EditableOrder? editableOrder;
  final OrderValidationResult? validation;
  final List<Promotion> activePromotions;
  final List<PromotionOpportunity> promotionOpportunities;
  final CommercialOrderTotals? totals;
  final Map<String, Object?> metadata;

  const CommercialOrder({
    this.orderId,
    this.customerId,
    this.input,
    this.editableOrder,
    this.validation,
    this.activePromotions = const [],
    this.promotionOpportunities = const [],
    this.totals,
    this.metadata = const {},
  });

  CommercialOrder copyWith({
    String? orderId,
    String? customerId,
    CommercialOrderInput? input,
    EditableOrder? editableOrder,
    OrderValidationResult? validation,
    List<Promotion>? activePromotions,
    List<PromotionOpportunity>? promotionOpportunities,
    CommercialOrderTotals? totals,
    Map<String, Object?>? metadata,
  }) {
    return CommercialOrder(
      orderId: orderId ?? this.orderId,
      customerId: customerId ?? this.customerId,
      input: input ?? this.input,
      editableOrder: editableOrder ?? this.editableOrder,
      validation: validation ?? this.validation,
      activePromotions: activePromotions ?? this.activePromotions,
      promotionOpportunities:
          promotionOpportunities ?? this.promotionOpportunities,
      totals: totals ?? this.totals,
      metadata: metadata ?? this.metadata,
    );
  }
}

class CommercialOrderInput {
  final List<CommercialOrderPurchaseHistoryEntry> purchaseHistory;
  final List<CommercialOrderNeedEstimate> estimatedNeeds;

  const CommercialOrderInput({
    this.purchaseHistory = const [],
    this.estimatedNeeds = const [],
  });
}

class CommercialOrderPurchaseHistoryEntry {
  final int productId;
  final int quantityPieces;

  const CommercialOrderPurchaseHistoryEntry({
    required this.productId,
    required this.quantityPieces,
  });
}

class CommercialOrderNeedEstimate {
  final int productId;
  final String productName;
  final String brand;
  final String presentation;
  final double suggestedQuantity;
  final String confidence;
  final double frequency;
  final double averageBought;

  const CommercialOrderNeedEstimate({
    required this.productId,
    required this.productName,
    required this.brand,
    required this.presentation,
    required this.suggestedQuantity,
    required this.confidence,
    required this.frequency,
    required this.averageBought,
  });
}

class CommercialOrderTotals {
  final int totalPieces;
  final double totalBoxesEquivalent;
  final int totalLines;
  final int totalFamilies;
  final double subtotal;
  final double grossSubtotal;
  final double discountTotal;
  final double giftValueTotal;
  final double finalTotal;
  final double netSubtotal;
  final double obtainedSavings;
  final double potentialSavings;
  final int appliedPromotions;
  final int suggestedPromotions;
  final double promotionBenefitTotal;

  const CommercialOrderTotals({
    required this.totalPieces,
    required this.totalBoxesEquivalent,
    required this.totalLines,
    required this.totalFamilies,
    required this.subtotal,
    required this.grossSubtotal,
    required this.discountTotal,
    required this.giftValueTotal,
    required this.finalTotal,
    required this.netSubtotal,
    required this.obtainedSavings,
    required this.potentialSavings,
    required this.appliedPromotions,
    required this.suggestedPromotions,
    required this.promotionBenefitTotal,
  });
}
