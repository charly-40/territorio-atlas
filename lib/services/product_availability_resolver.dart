import 'commercial_context_resolver.dart';
import 'commercial_data_access.dart';

enum ProductAvailabilityStatus {
  available,
  invalidInput,
  portfolioUnavailable,
  noProducts,
  dataAccessError,
}

class ProductAvailabilityResult {
  final ProductAvailabilityStatus status;
  final List<AvailableProduct> products;
  final String? failureReason;
  final CommercialDataAccessException? dataAccessException;

  const ProductAvailabilityResult._({
    required this.status,
    required this.products,
    required this.failureReason,
    required this.dataAccessException,
  });

  factory ProductAvailabilityResult.available(List<AvailableProduct> products) {
    return ProductAvailabilityResult._(
      status: ProductAvailabilityStatus.available,
      products: List<AvailableProduct>.unmodifiable(products),
      failureReason: null,
      dataAccessException: null,
    );
  }

  factory ProductAvailabilityResult.invalidInput(String reason) {
    return ProductAvailabilityResult._(
      status: ProductAvailabilityStatus.invalidInput,
      products: const [],
      failureReason: reason,
      dataAccessException: null,
    );
  }

  factory ProductAvailabilityResult.portfolioUnavailable({
    required String portfolioCode,
  }) {
    return ProductAvailabilityResult._(
      status: ProductAvailabilityStatus.portfolioUnavailable,
      products: const [],
      failureReason:
          'El portafolio $portfolioCode no esta presente en el contexto comercial.',
      dataAccessException: null,
    );
  }

  factory ProductAvailabilityResult.noProducts({
    required String portfolioCode,
    required String priceListCode,
  }) {
    return ProductAvailabilityResult._(
      status: ProductAvailabilityStatus.noProducts,
      products: const [],
      failureReason:
          'No se encontraron productos para portafolio $portfolioCode y lista $priceListCode.',
      dataAccessException: null,
    );
  }

  factory ProductAvailabilityResult.dataAccessError(
    CommercialDataAccessException error,
  ) {
    return ProductAvailabilityResult._(
      status: ProductAvailabilityStatus.dataAccessError,
      products: const [],
      failureReason: error.message,
      dataAccessException: error,
    );
  }

  bool get hasProducts => products.isNotEmpty;
}

class AvailableProduct {
  final String productCode;
  final CommercialProductRecord product;
  final String portfolioCode;
  final String priceListCode;
  final List<CommercialMultipleRecord> multiples;

  const AvailableProduct({
    required this.productCode,
    required this.product,
    required this.portfolioCode,
    required this.priceListCode,
    required this.multiples,
  });

  Map<String, Object?> get productFields => product.fields;
}

class ProductAvailabilityResolver {
  final CommercialDataReader _dataAccess;

  const ProductAvailabilityResolver(this._dataAccess);

  Future<ProductAvailabilityResult> resolve({
    required CommercialContext context,
    required String portfolioCode,
  }) async {
    final normalizedPortfolioCode = portfolioCode.trim();
    final priceListCode = context.priceListCode?.trim() ?? '';

    if (context.clientCode.trim().isEmpty) {
      return ProductAvailabilityResult.invalidInput(
        'CTECLI_CODIGO_K del contexto es obligatorio.',
      );
    }
    if (context.addressCode.trim().isEmpty) {
      return ProductAvailabilityResult.invalidInput(
        'CTEDIR_CODIGO_K del contexto es obligatorio.',
      );
    }
    if (priceListCode.isEmpty) {
      return ProductAvailabilityResult.invalidInput(
        'VTAPRL_CODIGO_K es obligatorio para consultar disponibilidad.',
      );
    }
    if (normalizedPortfolioCode.isEmpty) {
      return ProductAvailabilityResult.invalidInput(
        'CFGPTF_CODIGO_K debe recibirse explicitamente.',
      );
    }
    if (!_contextContainsPortfolio(context, normalizedPortfolioCode)) {
      return ProductAvailabilityResult.portfolioUnavailable(
        portfolioCode: normalizedPortfolioCode,
      );
    }

    try {
      final products = await _dataAccess.getAvailableProductsForPortfolio(
        portfolioCode: normalizedPortfolioCode,
        priceListCode: priceListCode,
      );
      if (products.isEmpty) {
        return ProductAvailabilityResult.noProducts(
          portfolioCode: normalizedPortfolioCode,
          priceListCode: priceListCode,
        );
      }

      final availableProducts = <AvailableProduct>[];
      for (final product in products) {
        final productCode = product.productCode?.trim() ?? '';
        if (productCode.isEmpty) {
          return ProductAvailabilityResult.dataAccessError(
            const CommercialDataAccessException(
              kind: CommercialDataAccessFailureKind.missingColumn,
              message:
                  'PRO_PRODUCTO no contiene PRODUC_CODIGO_K para un producto disponible.',
            ),
          );
        }

        final multiples = await _dataAccess.getProductMultiples(
          productCode: productCode,
        );
        availableProducts.add(
          AvailableProduct(
            productCode: productCode,
            product: product,
            portfolioCode: normalizedPortfolioCode,
            priceListCode: priceListCode,
            multiples: List<CommercialMultipleRecord>.unmodifiable(multiples),
          ),
        );
      }

      return ProductAvailabilityResult.available(availableProducts);
    } on CommercialDataAccessException catch (error) {
      return ProductAvailabilityResult.dataAccessError(error);
    }
  }

  bool _contextContainsPortfolio(
    CommercialContext context,
    String portfolioCode,
  ) {
    return _portfolioCodes(context).contains(portfolioCode);
  }

  Set<String> _portfolioCodes(CommercialContext context) {
    return {
      context.portfolios.standardPortfolioCode,
      context.portfolios.priorityPortfolioCode,
      context.portfolios.presalePortfolioCode,
      context.portfolios.priorityPresalePortfolioCode,
      context.portfolios.suggestedPortfolioCode,
      context.portfolios.prioritySuggestedPortfolioCode,
    }.whereType<String>().map((code) => code.trim()).where((code) {
      return code.isNotEmpty;
    }).toSet();
  }
}
