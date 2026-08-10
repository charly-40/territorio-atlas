class PromotionOpportunity {
  final String promotionId;

  final String description;

  final Map<int, double> missingProducts;

  final double potentialBenefit;

  final String commercialMessage;

  const PromotionOpportunity({
    required this.promotionId,

    required this.description,

    required this.missingProducts,

    required this.potentialBenefit,

    required this.commercialMessage,
  });
}
