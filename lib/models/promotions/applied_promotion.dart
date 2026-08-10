import 'promotion.dart';

class AppliedPromotion {
  final Promotion promotion;

  final double benefit;

  final Map<int, double> consumed;

  AppliedPromotion({
    required this.promotion,
    required this.benefit,
    required this.consumed,
  });
}
