import '../models/commercial_order.dart';
import 'commercial_catalog_service.dart';
import 'commercial_pipeline_steps.dart';
import 'commercial_pipeline_step.dart';
import 'order_builder_engine.dart';
import 'order_validation_engine.dart';
import 'totals_engine.dart';

class CommercialPipeline {
  final List<CommercialPipelineStep> steps;

  const CommercialPipeline({required this.steps});

  factory CommercialPipeline.initial({
    required CommercialCatalogService commercialCatalog,
  }) {
    return CommercialPipeline(
      steps: [
        OrderBuilderPipelineStep(
          engine: OrderBuilderEngine(commercialCatalog: commercialCatalog),
          commercialCatalog: commercialCatalog,
        ),
        OrderValidationPipelineStep(
          engine: OrderValidationEngine(commercialCatalog: commercialCatalog),
        ),
        PromotionPipelineStep(commercialCatalog: commercialCatalog),
        TotalsEngine(commercialCatalog: commercialCatalog),
      ],
    );
  }

  Future<CommercialOrder> execute(CommercialOrder initialOrder) async {
    var currentOrder = initialOrder;

    for (final step in steps) {
      currentOrder = await step.execute(currentOrder);
    }

    return currentOrder;
  }
}
