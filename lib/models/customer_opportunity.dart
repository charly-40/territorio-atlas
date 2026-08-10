class CustomerOpportunity {
  final String brand;

  final String presentation;

  final int customers;

  CustomerOpportunity({
    required this.brand,
    required this.presentation,
    required this.customers,
  });

  factory CustomerOpportunity.fromMap(Map<String, dynamic> map) {
    return CustomerOpportunity(
      brand: map['brand'] ?? '',

      presentation: map['presentation'] ?? '',

      customers: map['customers'] ?? 0,
    );
  }
}
