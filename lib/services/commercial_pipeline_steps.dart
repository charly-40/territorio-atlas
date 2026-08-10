import '../models/commercial_order.dart';
import '../models/need_estimate_item.dart';
import 'commercial_catalog_service.dart';
import 'commercial_pipeline_step.dart';
import 'order_builder_engine.dart';
import 'order_validation_engine.dart';
import 'promotions/promotion_opportunity_engine.dart';
import 'totals_engine.dart';

class OrderBuilderPipelineStep implements CommercialPipelineStep {
  final OrderBuilderEngine engine;
  final CommercialCatalogService commercialCatalog;

  const OrderBuilderPipelineStep({
    required this.engine,
    required this.commercialCatalog,
  });

  @override
  CommercialOrder execute(CommercialOrder order) {
    final input = order.input;

    if (input == null) {
      return order;
    }

    final editableOrder = engine.build(
      OrderBuilderInput(
        purchaseHistory: input.purchaseHistory
            .map(
              (entry) => OrderPurchaseHistoryEntry(
                productId: entry.productId,
                quantityPieces: entry.quantityPieces,
              ),
            )
            .toList(),
        estimatedNeeds: input.estimatedNeeds
            .map(
              (need) => NeedEstimateItem(
                productId: need.productId,
                productName: need.productName,
                brand: need.brand,
                presentation: need.presentation,
                suggestedQuantity: need.suggestedQuantity,
                confidence: need.confidence,
                frequency: need.frequency,
                averageBought: need.averageBought,
              ),
            )
            .toList(),
        catalogProducts: commercialCatalog.products,
        activePromotions: order.activePromotions,
      ),
    );

    return order.copyWith(editableOrder: editableOrder);
  }
}

class OrderValidationPipelineStep implements CommercialPipelineStep {
  final OrderValidationEngine engine;

  const OrderValidationPipelineStep({required this.engine});

  @override
  CommercialOrder execute(CommercialOrder order) {
    final editableOrder = order.editableOrder;

    if (editableOrder == null) {
      return order;
    }

    return order.copyWith(validation: engine.validate(editableOrder));
  }
}

class PromotionPipelineStep implements CommercialPipelineStep {
  final CommercialCatalogService commercialCatalog;

  const PromotionPipelineStep({required this.commercialCatalog});

  @override
  CommercialOrder execute(CommercialOrder order) {
    final editableOrder = order.editableOrder;

    if (editableOrder == null || order.activePromotions.isEmpty) {
      return order;
    }

    final opportunities = PromotionOpportunityEngine.evaluate(
      catalog: _promotionCatalog(),
      cart: _cartBoxesByProductId(order),
      promotions: order.activePromotions,
    );

    return order.copyWith(promotionOpportunities: opportunities);
  }

  Map<int, Map<String, Object?>> _promotionCatalog() {
    return {
      for (final product in commercialCatalog.products)
        product.productId: {
          'nombre': product.name,
          'marca': product.brand,
          'presentacion': product.presentation,
        },
    };
  }

  Map<int, double> _cartBoxesByProductId(CommercialOrder order) {
    final editableOrder = order.editableOrder;

    if (editableOrder == null) {
      return const {};
    }

    final cart = <int, double>{};

    for (final line in editableOrder.lines) {
      final piecesPerBox = commercialCatalog.getPiecesPerBox(line.productId);

      if (piecesPerBox == null || piecesPerBox <= 0) {
        continue;
      }

      cart[line.productId] = line.quantityPieces / piecesPerBox;
    }

    return cart;
  }
}

class TotalsPipelineStep implements CommercialPipelineStep {
  final TotalsEngine engine;

  TotalsPipelineStep({required CommercialCatalogService commercialCatalog})
    : engine = TotalsEngine(commercialCatalog: commercialCatalog);

  @override
  CommercialOrder execute(CommercialOrder order) {
    return engine.execute(order);
  }
}
