class CommercialCart {
  final Map<int, double> originalPS;

  final Map<int, double> currentPA;

  CommercialCart({required this.originalPS})
    : currentPA = Map<int, double>.from(originalPS);

  double getQuantity(int productId) {
    return currentPA[productId] ?? 0;
  }

  void addQuantity(int productId, double qty) {
    currentPA[productId] = (currentPA[productId] ?? 0) + qty;
  }

  void removeQuantity(int productId, double qty) {
    final current = currentPA[productId] ?? 0;

    final updated = current - qty;

    if (updated <= 0) {
      currentPA.remove(productId);
    } else {
      currentPA[productId] = updated;
    }
  }

  void resetToPS() {
    currentPA
      ..clear()
      ..addAll(originalPS);
  }
}
