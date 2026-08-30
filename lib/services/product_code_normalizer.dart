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
    if (original.length > 4 && original.startsWith('1')) {
      final candidate = original.substring(1);
      if (int.tryParse(candidate) != null) {
        return NormalizedProductCode(
          originalCode: original,
          baseCode: candidate,
          variantCode: original.substring(0, 1),
        );
      }
    }

    return NormalizedProductCode(
      originalCode: original,
      baseCode: original,
      variantCode: null,
    );
  }
}
