import 'promotion.dart';
import 'promotion_benefit.dart';
import 'combo_requirement.dart';

class ComboPromotion extends Promotion {
  final List<ComboRequirement> requirements;

  final PromotionBenefit benefit;

  ComboPromotion({
    required super.id,
    required super.active,
    required super.model,
    required super.description,
    required this.requirements,
    required this.benefit,
  });
}
