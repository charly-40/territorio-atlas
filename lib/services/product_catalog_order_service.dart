class ProductCatalogOrderService {
  static int compareProductIds(
    int leftProductId,
    int rightProductId,
    Map<int, dynamic> catalog,
  ) {
    final leftOrder = displayOrder(leftProductId, catalog);
    final rightOrder = displayOrder(rightProductId, catalog);

    final orderCompare = leftOrder.compareTo(rightOrder);

    if (orderCompare != 0) {
      return orderCompare;
    }

    return leftProductId.compareTo(rightProductId);
  }

  static int displayOrder(int productId, Map<int, dynamic> catalog) {
    final product = catalog[productId];

    if (product is Map) {
      final value = _firstNumber([
        product['displayOrder'],
        product['display_order'],
        product['orden_display'],
        product['orden_catalogo'],
        product['orden'],
        product['order'],
      ]);

      if (value != null) {
        return value;
      }
    }

    return productId;
  }

  static int? _firstNumber(List<Object?> values) {
    for (final value in values) {
      if (value is int) {
        return value;
      }

      if (value is num) {
        return value.toInt();
      }

      final parsed = int.tryParse(value?.toString() ?? '');

      if (parsed != null) {
        return parsed;
      }
    }

    return null;
  }
}
