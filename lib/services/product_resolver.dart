class ProductResolver {
  static String normalizeCode(String code) {
    if (code.startsWith('1') && code.length == 5) {
      return code.substring(1);
    }

    return code;
  }

  static Map<String, dynamic>? resolveProduct({
    required String productCode,

    required List<dynamic> catalog,
  }) {
    final normalized = normalizeCode(productCode);

    try {
      return catalog.firstWhere((product) {
        return product['id_producto'].toString() == normalized;
      });
    } catch (_) {
      return null;
    }
  }
}
