class PromotionBenefit {
  final String type;

  final double amount;

  final int? productId;

  final double? pieces;

  PromotionBenefit({
    required this.type,
    required this.amount,
    this.productId,
    this.pieces,
  });
}
