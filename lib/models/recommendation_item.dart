class RecommendationItem {
  final String productName;

  final int productId;

  final double suggestedBoxes;

  final double frequency;

  final double averageBoxes;

  final double priority;

  final double purchaseVisits;

  final double totalVisits;

  final double consumptionIntensity;

  final double missingRisk;

  final double purchaseConsistency;

  final int nearbyCustomers;

  final List<String> nearbyNames;

  final bool isOpportunity;

  final bool isMissingCandidate;

  final String recommendationType;

  final String commercialReason;

  final String dominantFamily;

  const RecommendationItem({
    required this.productName,
    required this.productId,
    required this.suggestedBoxes,
    required this.frequency,
    required this.averageBoxes,
    required this.priority,
    required this.purchaseVisits,
    required this.totalVisits,
    required this.consumptionIntensity,
    required this.missingRisk,
    required this.purchaseConsistency,
    required this.recommendationType,
    required this.commercialReason,
    required this.dominantFamily,
    this.nearbyCustomers = 0,
    this.nearbyNames = const [],
    this.isOpportunity = false,
    this.isMissingCandidate = false,
  });
}
