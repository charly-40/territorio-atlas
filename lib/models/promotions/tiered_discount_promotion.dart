import 'promotion.dart';
import 'promotion_tier.dart';

class TieredDiscountPromotion extends Promotion {
  final List<int> productIds;

  final List<PromotionTier> tiers;

  TieredDiscountPromotion({
    required super.id,
    required super.active,
    required super.model,
    required super.description,
    required this.productIds,
    required this.tiers,
  });
}
