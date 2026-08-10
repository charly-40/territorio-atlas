import 'promotion.dart';
import 'promotion_benefit.dart';

class FixedDiscountPromotion extends Promotion {
  final List<int> productIds;

  final double minBoxes;

  final PromotionBenefit benefit;

  FixedDiscountPromotion({
    required super.id,
    required super.active,
    required super.model,
    required super.description,
    required this.productIds,
    required this.minBoxes,
    required this.benefit,
  });
}
