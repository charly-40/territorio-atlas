import '../models/commercial_order.dart';
import '../models/promotions/combo_promotion.dart';
import '../models/promotions/fixed_discount_promotion.dart';
import '../models/promotions/gift_promotion.dart';
import '../models/promotions/promotion.dart';
import '../models/promotions/tiered_discount_promotion.dart';
import 'commercial_catalog_service.dart';
import 'commercial_pipeline_step.dart';

class TotalsEngine implements CommercialPipelineStep {
  final CommercialCatalogService commercialCatalog;

  const TotalsEngine({required this.commercialCatalog});

  @override
  CommercialOrder execute(CommercialOrder order) {
    final editableOrder = order.editableOrder;

    if (editableOrder == null) {
      return order;
    }

    var totalBoxesEquivalent = 0.0;
    var subtotal = 0.0;

    for (final line in editableOrder.lines) {
      final piecesPerBox = commercialCatalog.getPiecesPerBox(line.productId);
      final pricePerPiece = commercialCatalog.getPricePerPiece(line.productId);

      if (piecesPerBox != null && piecesPerBox > 0) {
        totalBoxesEquivalent += line.quantityPieces / piecesPerBox;
      }

      if (pricePerPiece != null) {
        subtotal += line.quantityPieces * pricePerPiece;
      }
    }

    final promotionTotals = _promotionTotals(order);
    final finalTotal = subtotal - promotionTotals.discountTotal;

    return order.copyWith(
      totals: CommercialOrderTotals(
        totalPieces: editableOrder.totalPieces,
        totalBoxesEquivalent: totalBoxesEquivalent,
        totalLines: editableOrder.lines.length,
        totalFamilies: editableOrder.groups.length,
        subtotal: subtotal,
        grossSubtotal: subtotal,
        discountTotal: promotionTotals.discountTotal,
        giftValueTotal: promotionTotals.giftValueTotal,
        finalTotal: finalTotal,
        netSubtotal: finalTotal,
        obtainedSavings: promotionTotals.obtainedSavings,
        potentialSavings: promotionTotals.potentialSavings,
        appliedPromotions: promotionTotals.appliedPromotions,
        suggestedPromotions: promotionTotals.suggestedPromotions,
        promotionBenefitTotal: promotionTotals.totalBenefit,
      ),
    );
  }

  _PromotionTotals _promotionTotals(CommercialOrder order) {
    final promotionsById = {
      for (final promotion in order.activePromotions) promotion.id: promotion,
    };
    var discountTotal = 0.0;
    var giftValueTotal = 0.0;
    var obtainedSavings = 0.0;
    var potentialSavings = 0.0;
    var appliedPromotions = 0;
    var suggestedPromotions = 0;

    for (final opportunity in order.promotionOpportunities) {
      final isApplied = opportunity.missingProducts.isEmpty;
      final promotion = promotionsById[opportunity.promotionId];
      final benefit = opportunity.potentialBenefit;

      if (isApplied) {
        appliedPromotions++;
        obtainedSavings += benefit;

        if (_isGiftPromotion(promotion)) {
          giftValueTotal += benefit;
        } else if (_isDiscountPromotion(promotion)) {
          discountTotal += benefit;
        }
      } else {
        suggestedPromotions++;
        potentialSavings += benefit;
      }
    }

    return _PromotionTotals(
      discountTotal: discountTotal,
      giftValueTotal: giftValueTotal,
      obtainedSavings: obtainedSavings,
      potentialSavings: potentialSavings,
      appliedPromotions: appliedPromotions,
      suggestedPromotions: suggestedPromotions,
    );
  }

  bool _isGiftPromotion(Promotion? promotion) {
    if (promotion is GiftPromotion) {
      return true;
    }

    if (promotion is ComboPromotion) {
      final benefit = promotion.benefit;
      return benefit.productId != null ||
          benefit.pieces != null ||
          benefit.type.toLowerCase().contains('regalo');
    }

    return false;
  }

  bool _isDiscountPromotion(Promotion? promotion) {
    if (promotion == null) {
      return false;
    }

    if (promotion is FixedDiscountPromotion ||
        promotion is TieredDiscountPromotion) {
      return true;
    }

    if (promotion is ComboPromotion) {
      return promotion.benefit.type.toLowerCase().contains('descuento');
    }

    return false;
  }
}

class _PromotionTotals {
  final double discountTotal;
  final double giftValueTotal;
  final double obtainedSavings;
  final double potentialSavings;
  final int appliedPromotions;
  final int suggestedPromotions;

  const _PromotionTotals({
    required this.discountTotal,
    required this.giftValueTotal,
    required this.obtainedSavings,
    required this.potentialSavings,
    required this.appliedPromotions,
    required this.suggestedPromotions,
  });

  double get totalBenefit => obtainedSavings + potentialSavings;
}
