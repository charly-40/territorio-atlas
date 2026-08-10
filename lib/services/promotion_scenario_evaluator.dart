import '../models/promotions/promotion.dart';
import '../models/promotions/promotion_scenario.dart';
import '../models/promotions/applied_promotion.dart';
import '../models/promotions/fixed_discount_promotion.dart';
import '../models/promotions/tiered_discount_promotion.dart';
import '../models/promotions/promotion_tier.dart';

class PromotionScenarioEvaluator {
  static PromotionScenario evaluate({
    required Map<int, double> cart,

    required List<Promotion> promotions,
  }) {
    final remaining = Map<int, double>.from(cart);

    final applied = <AppliedPromotion>[];

    double totalBenefit = 0;

    final activePromotions = promotions.where((p) => p.active).toList();

    for (final promo in activePromotions) {
      if (promo is FixedDiscountPromotion) {
        final result = _evaluateFixedDiscount(promo, remaining);

        if (result != null) {
          applied.add(result);

          totalBenefit += result.benefit;

          _consumeProducts(remaining, result.consumed);
        }
      }

      if (promo is TieredDiscountPromotion) {
        final result = _evaluateTieredDiscount(promo, remaining);

        if (result != null) {
          applied.add(result);

          totalBenefit += result.benefit;

          _consumeProducts(remaining, result.consumed);
        }
      }
    }

    return PromotionScenario(
      totalBenefit: totalBenefit,
      appliedPromotions: applied,
      remaining: remaining,
    );
  }

  static AppliedPromotion? _evaluateFixedDiscount(
    FixedDiscountPromotion promo,

    Map<int, double> remaining,
  ) {
    double qty = 0;

    for (final id in promo.productIds) {
      qty += remaining[id] ?? 0;
    }

    if (qty < promo.minBoxes) {
      return null;
    }

    final benefit = qty * promo.benefit.amount;

    return AppliedPromotion(
      promotion: promo,

      benefit: benefit,

      consumed: _consumptionForProductGroup(remaining, promo.productIds, qty),
    );
  }

  static AppliedPromotion? _evaluateTieredDiscount(
    TieredDiscountPromotion promo,

    Map<int, double> remaining,
  ) {
    double qty = 0;

    for (final id in promo.productIds) {
      qty += remaining[id] ?? 0;
    }

    PromotionTier? bestTier;

    for (final tier in promo.tiers) {
      if (qty >= tier.minBoxes) {
        if (bestTier == null || tier.minBoxes > bestTier.minBoxes) {
          bestTier = tier;
        }
      }
    }

    if (bestTier == null) {
      return null;
    }

    final benefit = qty * bestTier.discountPerBox;

    return AppliedPromotion(
      promotion: promo,

      benefit: benefit,

      consumed: _consumptionForProductGroup(remaining, promo.productIds, qty),
    );
  }

  static Map<int, double> _consumptionForProductGroup(
    Map<int, double> remaining,
    List<int> productIds,
    double quantity,
  ) {
    if (quantity <= 0) {
      return const {};
    }

    var pending = quantity;
    final consumed = <int, double>{};

    for (final productId in productIds) {
      if (pending <= 0) {
        break;
      }

      final available = remaining[productId] ?? 0;

      if (available <= 0) {
        continue;
      }

      final used = available < pending ? available : pending;
      consumed[productId] = used;
      pending -= used;
    }

    return consumed;
  }

  static void _consumeProducts(
    Map<int, double> remaining,

    Map<int, double> consumed,
  ) {
    consumed.forEach((productId, qty) {
      final current = remaining[productId] ?? 0;

      final updated = current - qty;

      if (updated <= 0) {
        remaining.remove(productId);
      } else {
        remaining[productId] = updated;
      }
    });
  }
}
