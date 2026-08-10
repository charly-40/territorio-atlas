class NeedEstimateItem {
  final int productId;

  final String productName;

  final String brand;

  final String presentation;

  final double suggestedQuantity;

  final String confidence;

  final double frequency;

  final double averageBought;

  const NeedEstimateItem({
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
