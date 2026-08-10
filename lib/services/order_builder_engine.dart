import '../models/editable_order.dart';
import '../models/need_estimate_item.dart';
import '../models/promotions/promotion.dart';
import 'commercial_catalog_service.dart';

class OrderPurchaseHistoryEntry {
  final int productId;
  final int quantityPieces;

  const OrderPurchaseHistoryEntry({
    required this.productId,
    required this.quantityPieces,
  });
}

class OrderBuilderInput {
  final List<OrderPurchaseHistoryEntry> purchaseHistory;
  final List<NeedEstimateItem> estimatedNeeds;
  final List<CommercialCatalogProduct> catalogProducts;
  final List<Promotion> activePromotions;

  const OrderBuilderInput({
    required this.purchaseHistory,
    required this.estimatedNeeds,
    required this.catalogProducts,
    required this.activePromotions,
  });
}

class OrderBuilderEngine {
  final CommercialCatalogService commercialCatalog;

  const OrderBuilderEngine({required this.commercialCatalog});

  EditableOrder build(OrderBuilderInput input) {
    final productsById = {
      for (final product in input.catalogProducts) product.productId: product,
    };
    final familyIndex = _FamilyIndex(input.catalogProducts, commercialCatalog);
    final history = _HistoryIndex(input.purchaseHistory, productsById);
    final quantities = <int, int>{};

    for (final need in input.estimatedNeeds) {
      final product = commercialCatalog.getProduct(need.productId);

      if (product == null) {
        continue;
      }

      final profile = commercialCatalog.getCommercialProfile(product.productId);

      if (profile == null) {
        continue;
      }

      final requestedPieces = _estimatedPieces(need, product, profile);

      if (requestedPieces <= 0) {
        continue;
      }

      if (profile.modoCaptura == 'familia') {
        final familyProducts = familyIndex.productsFor(product);
        final normalizedFamilyPieces = _normalizeFamilyPieces(
          requestedPieces,
          profile,
        );
        final expanded = _expandFamilyPieces(
          totalPieces: normalizedFamilyPieces,
          products: familyProducts,
          history: history,
          profile: profile,
        );

        expanded.forEach((productId, pieces) {
          quantities[productId] = (quantities[productId] ?? 0) + pieces;
        });
      } else {
        final normalizedPieces = _normalizeProductPieces(
          requestedPieces,
          profile,
        );

        if (normalizedPieces > 0) {
          quantities[product.productId] =
              (quantities[product.productId] ?? 0) + normalizedPieces;
        }
      }
    }

    final lines =
        quantities.entries
            .map((entry) {
              final product = commercialCatalog.getProduct(entry.key);
              final profile = product == null
                  ? null
                  : commercialCatalog.getCommercialProfile(product.productId);

              if (product == null || profile == null) {
                return null;
              }

              return EditableOrderLine(
                productId: product.productId,
                productName: product.name,
                brand: product.brand,
                presentation: product.presentation,
                profileId: profile.key,
                quantityPieces: entry.value,
                unitSalePieces: profile.unidadVentaPiezas,
                incrementPieces: profile.effectiveIncrementoPiezas,
                captureMode: profile.modoCaptura,
                fractionalSale: profile.ventaFraccionada,
                showFlavors: profile.mostrarSabores,
              );
            })
            .whereType<EditableOrderLine>()
            .toList()
          ..sort((a, b) {
            final orderCompare =
                (commercialCatalog.getCommercialOrder(a.productId) ??
                        a.productId)
                    .compareTo(
                      commercialCatalog.getCommercialOrder(b.productId) ??
                          b.productId,
                    );

            if (orderCompare != 0) {
              return orderCompare;
            }

            return a.productId.compareTo(b.productId);
          });

    return EditableOrder(
      lines: List<EditableOrderLine>.unmodifiable(lines),
      groups: List<EditableOrderGroup>.unmodifiable(_buildGroups(lines)),
    );
  }

  int _estimatedPieces(
    NeedEstimateItem need,
    CommercialCatalogProduct product,
    CommercialCatalogProfile profile,
  ) {
    final piecesPerBox = product.piecesPerBox <= 0
        ? profile.unidadVentaPiezas
        : product.piecesPerBox;

    return (need.suggestedQuantity * piecesPerBox).round();
  }

  int _normalizeFamilyPieces(
    int quantityPieces,
    CommercialCatalogProfile profile,
  ) {
    if (quantityPieces < profile.capturaMinimaPiezas) {
      return profile.capturaMinimaPiezas;
    }

    if (profile.ventaFraccionada) {
      return _roundToIncrement(
        quantityPieces,
        profile.effectiveIncrementoPiezas,
      );
    }

    return _roundToIncrement(quantityPieces, profile.unidadVentaPiezas);
  }

  int _normalizeProductPieces(
    int quantityPieces,
    CommercialCatalogProfile profile,
  ) {
    final minimum = profile.capturaMinimaPiezas;
    final base = quantityPieces < minimum ? minimum : quantityPieces;
    return _roundToIncrement(base, profile.effectiveIncrementoPiezas);
  }

  Map<int, int> _expandFamilyPieces({
    required int totalPieces,
    required List<CommercialCatalogProduct> products,
    required _HistoryIndex history,
    required CommercialCatalogProfile profile,
  }) {
    if (products.isEmpty || totalPieces <= 0) {
      return const {};
    }

    final expanded = <int, int>{};
    final rankedProducts = [...products]
      ..sort((a, b) {
        final left = history.quantityFor(a.productId);
        final right = history.quantityFor(b.productId);
        final historyCompare = right.compareTo(left);

        if (historyCompare != 0) {
          return historyCompare;
        }

        return a.productId.compareTo(b.productId);
      });

    final totalHistory = rankedProducts.fold<int>(
      0,
      (total, product) => total + history.quantityFor(product.productId),
    );

    if (totalHistory <= 0) {
      expanded[rankedProducts.first.productId] = totalPieces;
      return expanded;
    }

    var assigned = 0;

    for (var index = 0; index < rankedProducts.length; index++) {
      final product = rankedProducts[index];
      final isLast = index == rankedProducts.length - 1;
      final pieces = isLast
          ? totalPieces - assigned
          : ((totalPieces * history.quantityFor(product.productId)) /
                    totalHistory)
                .round();

      if (pieces <= 0) {
        continue;
      }

      final normalizedPieces = profile.ventaFraccionada
          ? pieces
          : _roundToIncrement(pieces, profile.unidadVentaPiezas);

      if (normalizedPieces <= 0) {
        continue;
      }

      expanded[product.productId] = normalizedPieces;
      assigned += normalizedPieces;
    }

    final difference = totalPieces - assigned;

    if (difference != 0 && expanded.isNotEmpty) {
      final firstProductId = expanded.keys.first;
      expanded[firstProductId] = (expanded[firstProductId] ?? 0) + difference;
    }

    return expanded;
  }

  List<EditableOrderGroup> _buildGroups(List<EditableOrderLine> lines) {
    final grouped = <String, List<EditableOrderLine>>{};

    for (final line in lines) {
      grouped.putIfAbsent(line.profileId, () => []).add(line);
    }

    return grouped.entries.map((entry) {
      final lines = entry.value;
      final first = lines.first;
      final profile = commercialCatalog.getCommercialProfile(first.productId);

      return EditableOrderGroup(
        profileId: entry.key,
        captureMode: first.captureMode,
        allowAssortment: profile?.permiteSurtido ?? false,
        showFlavors: first.showFlavors,
        totalPieces: lines.fold<int>(
          0,
          (total, line) => total + line.quantityPieces,
        ),
        productIds: List<int>.unmodifiable(lines.map((line) => line.productId)),
      );
    }).toList();
  }

  int _roundToIncrement(int value, int increment) {
    if (increment <= 0) {
      return value;
    }

    return ((value / increment).round() * increment);
  }
}

class _FamilyIndex {
  final Map<String, List<CommercialCatalogProduct>> _productsByProfile = {};
  final CommercialCatalogService _catalog;

  _FamilyIndex(
    List<CommercialCatalogProduct> products,
    CommercialCatalogService catalog,
  ) : _catalog = catalog {
    for (final product in products) {
      final profile = catalog.getCommercialProfile(product.productId);

      if (profile == null) {
        continue;
      }

      _productsByProfile.putIfAbsent(profile.key, () => []).add(product);
    }
  }

  List<CommercialCatalogProduct> productsFor(CommercialCatalogProduct product) {
    final profile = _catalog.getCommercialProfile(product.productId);

    if (profile == null) {
      return [product];
    }

    return _productsByProfile[profile.key] ?? [product];
  }
}

class _HistoryIndex {
  final Map<int, int> _piecesByProductId = {};

  _HistoryIndex(
    List<OrderPurchaseHistoryEntry> history,
    Map<int, CommercialCatalogProduct> productsById,
  ) {
    for (final entry in history) {
      if (!productsById.containsKey(entry.productId)) {
        continue;
      }

      _piecesByProductId[entry.productId] =
          (_piecesByProductId[entry.productId] ?? 0) + entry.quantityPieces;
    }
  }

  int quantityFor(int productId) {
    return _piecesByProductId[productId] ?? 0;
  }
}
