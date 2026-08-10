class PromotionBenefitResult {
  final String description;

  final double monetaryValue;

  const PromotionBenefitResult({
    required this.description,

    required this.monetaryValue,
  });
}

class PromotionBenefitResolver {
  static PromotionBenefitResult resolveGiftBenefit({
    required Map<String, dynamic> benefit,

    required Map<int, dynamic> catalog,
  }) {
    final productId = benefit['producto_id'] as int;

    final pieces = benefit['piezas'] as int;

    final product = catalog[productId];

    if (product == null) {
      return const PromotionBenefitResult(
        description: 'Regalo promocional',

        monetaryValue: 0,
      );
    }

    final productName = product['nombre'].toString();

    final resalePrice = (product['precio_reventa'] as num).toDouble();

    final piecesPerBox = (product['piezas_caja'] as num).toDouble();

    final publicUnitPrice = resalePrice / piecesPerBox;

    final totalValue = publicUnitPrice * pieces;

    return PromotionBenefitResult(
      description:
          '$pieces piezas de '
          '$productName',

      monetaryValue: totalValue,
    );
  }
}
