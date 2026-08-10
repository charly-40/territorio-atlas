class CustomerInsight {
  final String brand;

  final String presentation;

  final double daysSinceLastPurchase;

  final double avgFrequencyDays;

  final double delayDays;

  final double totalBoxes;

  final int purchases;

  final double averageBoxes;

  CustomerInsight({
    required this.brand,
    required this.presentation,
    required this.daysSinceLastPurchase,
    required this.avgFrequencyDays,
    required this.delayDays,
    required this.totalBoxes,
    required this.purchases,
    required this.averageBoxes,
  });

  factory CustomerInsight.fromMap(Map<String, dynamic> map) {
    final daysSinceLastPurchase = (map['days_since_last_purchase'] ?? 0)
        .toDouble();

    final avgFrequencyDays = (map['avg_frequency_days'] ?? 0).toDouble();

    final totalBoxes = (map['total_boxes'] ?? 0).toDouble();

    final purchases = (map['purchases'] ?? 0) as int;

    final averageBoxes = purchases > 0 ? totalBoxes / purchases : 0;

    return CustomerInsight(
      brand: map['brand'] ?? '',

      presentation: map['presentation'] ?? '',

      daysSinceLastPurchase: daysSinceLastPurchase,

      avgFrequencyDays: avgFrequencyDays,

      delayDays: daysSinceLastPurchase - avgFrequencyDays,

      totalBoxes: totalBoxes,

      purchases: purchases,

      averageBoxes: averageBoxes,
    );
  }
}
