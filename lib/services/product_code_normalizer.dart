class NormalizedProductCode {
  final String originalCode;
  final String baseCode;
  final String? variantCode;

  const NormalizedProductCode({
    required this.originalCode,
    required this.baseCode,
    required this.variantCode,
  });

  bool get hasVariant => variantCode != null && variantCode!.isNotEmpty;
}

class ProductCodeNormalizer {
  const ProductCodeNormalizer();

  NormalizedProductCode normalize(String productCode) {
    final original = productCode.trim();
    // PRODUC_CODIGO_K is the commercial identity used by FROID in its
    // product, multiples and price-list tables.  A leading "1" is not a
    // variant marker: for example, 15105 and 5105 are distinct products.
    // Keep the code intact so callers that use baseCode (including pricing)
    // never query a different commercial product.
    return NormalizedProductCode(
      originalCode: original,
      baseCode: original,
      variantCode: null,
    );
  }
}
