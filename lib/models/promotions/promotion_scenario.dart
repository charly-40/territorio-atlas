import 'applied_promotion.dart';

class PromotionScenario {
  final double totalBenefit;

  final List<AppliedPromotion> appliedPromotions;

  final Map<int, double> remaining;

  PromotionScenario({
    required this.totalBenefit,
    required this.appliedPromotions,
    required this.remaining,
  });
}
