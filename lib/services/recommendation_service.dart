import '../db/database_helper.dart';
import '../models/editable_order.dart';
import '../models/need_estimate_item.dart';
import '../models/recommendation_item.dart';
import 'commercial_catalog_service.dart';
import 'order_builder_engine.dart';
import 'order_validation_engine.dart';
import 'product_catalog_order_service.dart';
import 'product_catalog_service.dart';
import 'product_name_service.dart';
import 'nearby_customer_service.dart';
import 'promotions/promotion_repository.dart';

class RecommendationService {
  Future<List<RecommendationItem>> getSuggestedOrder(String customerId) async {
    final db = await DatabaseHelper.instance.database;
    const recentVisitsWindow = 24;
    const recentWeight = 0.7;
    const historicalWeight = 0.3;

    final nearbyCustomerService = NearbyCustomerService();
    final catalog = await ProductCatalogService().loadCatalogMap();

    final customerData = await db.rawQuery(
      '''
      SELECT
        lat,
        lng

      FROM clients

      WHERE external_id = ?
      ''',
      [customerId],
    );

    List nearbyCustomers = [];

    if (customerData.isNotEmpty) {
      final lat = (customerData.first['lat'] as num).toDouble();

      final lng = (customerData.first['lng'] as num).toDouble();

      nearbyCustomers = await nearbyCustomerService.getNearbyCustomers(
        lat: lat,
        lng: lng,
      );

      nearbyCustomers = nearbyCustomers
          .where((e) => e.toString() != customerId)
          .toList();
    }

    final allVisits = await db.rawQuery(
      '''
      SELECT DISTINCT sale_date

      FROM sales_history

      WHERE customer_id = ?

      ORDER BY sale_date
      ''',
      [customerId],
    );

    final allDates = allVisits.map((e) => e['sale_date'].toString()).toList()
      ..sort((a, b) {
        final aDate = _parseSaleDate(a);
        final bDate = _parseSaleDate(b);

        if (aDate == null && bDate == null) {
          return a.compareTo(b);
        }

        if (aDate == null) {
          return -1;
        }

        if (bDate == null) {
          return 1;
        }

        return aDate.compareTo(bDate);
      });

    final recentVisitCount = allDates.length < recentVisitsWindow
        ? allDates.length
        : recentVisitsWindow;

    final recentDates = recentVisitCount > 0
        ? allDates.sublist(allDates.length - recentVisitCount)
        : <String>[];

    final recentDateSet = recentDates.toSet();

    final result = await db.rawQuery(
      '''
      SELECT
        product_id,

        brand,

        presentation,

        COUNT(*)
          as purchase_visits,

        (
          SELECT COUNT(
            DISTINCT sale_date
          )

          FROM sales_history

          WHERE customer_id = ?
        )
        as total_visits,

        ROUND(
          AVG(
            total_visit_boxes
          ),
          2
        )
        as average_boxes

      FROM (

        SELECT
          COALESCE(product_id, 0)
            as product_id,

          brand,

          presentation,

          sale_date,

          SUM(
            sold_boxes
          )
          as total_visit_boxes

        FROM sales_history

        WHERE customer_id = ?
        AND sold_boxes > 0

        GROUP BY
          COALESCE(product_id, 0),
          brand,
          presentation,
          sale_date

      ) visit_totals

      GROUP BY
        product_id,
        brand,
        presentation

      HAVING purchase_visits >= 1
      ''',
      [customerId, customerId],
    );

    final suggestions = <RecommendationItem>[];

    for (final row in result) {
      final brand = row['brand'].toString();

      final presentation = row['presentation'].toString();

      final productId = (row['product_id'] as num).toInt();

      final purchaseVisits = ((row['purchase_visits'] ?? 0) as num).toDouble();

      final totalVisits = ((row['total_visits'] ?? 0) as num).toDouble();

      final historicalAverageBoxes = ((row['average_boxes'] ?? 0) as num)
          .toDouble();

      if (totalVisits <= 0) {
        continue;
      }

      final frequency = purchaseVisits / totalVisits;

      final productVisits = (await db.rawQuery(
        '''
  SELECT
    sale_date,
    SUM(sold_boxes) as visit_boxes

  FROM sales_history

  WHERE customer_id = ?
  AND COALESCE(product_id, 0) = ?
  AND brand = ?
  AND presentation = ?
  AND sold_boxes > 0

  GROUP BY sale_date
  ''',
        [customerId, productId, brand, presentation],
      )).map((row) => Map<String, Object?>.from(row)).toList();

      if (productVisits.isEmpty) {
        continue;
      }

      productVisits.sort((a, b) {
        final aDate = _parseSaleDate(a['sale_date'].toString());
        final bDate = _parseSaleDate(b['sale_date'].toString());

        if (aDate == null && bDate == null) {
          return a['sale_date'].toString().compareTo(b['sale_date'].toString());
        }

        if (aDate == null) {
          return -1;
        }

        if (bDate == null) {
          return 1;
        }

        return aDate.compareTo(bDate);
      });

      final productValues = productVisits
          .map((e) => ((e['visit_boxes'] ?? 0) as num).toDouble())
          .toList();

      final productDates = productVisits
          .map((e) => e['sale_date'].toString())
          .toList();

      final recentProductVisits = productVisits
          .where((row) => recentDateSet.contains(row['sale_date'].toString()))
          .toList();

      final recentPurchaseVisits = recentProductVisits.length.toDouble();

      final recentFrequency = recentVisitCount > 0
          ? recentPurchaseVisits / recentVisitCount
          : frequency;

      final blendedFrequency = recentProductVisits.isNotEmpty
          ? (recentFrequency * recentWeight) + (frequency * historicalWeight)
          : frequency;

      final recentAverageBoxes = _average(
        recentProductVisits.map(
          (row) => ((row['visit_boxes'] ?? 0) as num).toDouble(),
        ),
      );

      final averageBoxes = recentProductVisits.isNotEmpty
          ? (recentAverageBoxes * recentWeight) +
                (historicalAverageBoxes * historicalWeight)
          : historicalAverageBoxes;

      final intensity = averageBoxes * blendedFrequency;

      int currentVisitGap = 0;

      double averageVisitGap = 0;

      if (allVisits.isNotEmpty && productVisits.isNotEmpty) {
        final lastProductVisit = productDates.last;

        final lastIndex = allDates.indexOf(lastProductVisit);

        currentVisitGap = (allDates.length - 1) - lastIndex;

        if (productVisits.length >= 2) {
          final purchaseIndexes = productDates
              .map((date) => allDates.indexOf(date))
              .where((index) => index >= 0)
              .toList();

          int totalGap = 0;

          for (int i = 1; i < purchaseIndexes.length; i++) {
            totalGap += purchaseIndexes[i] - purchaseIndexes[i - 1];
          }

          averageVisitGap = totalGap / (purchaseIndexes.length - 1);
        }
      }

      final historicalConsistency = _calculateConsistency(
        values: productValues,
        averageBoxes: historicalAverageBoxes,
      );

      final recentConsistency = recentProductVisits.length >= 2
          ? _calculateConsistency(
              values: recentProductVisits
                  .map((e) => ((e['visit_boxes'] ?? 0) as num).toDouble())
                  .toList(),
              averageBoxes: recentAverageBoxes,
            )
          : historicalConsistency;

      final consistency = recentProductVisits.isNotEmpty
          ? (recentConsistency * recentWeight) +
                (historicalConsistency * historicalWeight)
          : historicalConsistency;

      final nowWeekday = DateTime.now().weekday;

      final historicalWeekdayFactor = _sameWeekdayRatio(
        dates: productDates,
        weekday: nowWeekday,
      );

      final recentWeekdayFactor = recentProductVisits.isNotEmpty
          ? _sameWeekdayRatio(
              dates: recentProductVisits
                  .map((row) => row['sale_date'].toString())
                  .toList(),
              weekday: nowWeekday,
            )
          : historicalWeekdayFactor;

      final weekdayFactor = recentProductVisits.isNotEmpty
          ? (recentWeekdayFactor * recentWeight) +
                (historicalWeekdayFactor * historicalWeight)
          : historicalWeekdayFactor;

      final dueFactor = averageVisitGap > 0
          ? (currentVisitGap / averageVisitGap).clamp(0.0, 1.0)
          : blendedFrequency.clamp(0.2, 0.9);

      final normalized = _preserveHistoricalQuantity(averageBoxes);

      if (normalized <= 0) {
        continue;
      }

      int nearbyCount = 0;

      List<String> nearbyNames = [];
      double nearbySupport = 0;

      if (nearbyCustomers.isNotEmpty) {
        final placeholders = nearbyCustomers.map((_) => '?').join(',');

        final nearbyResult = await db.rawQuery(
          '''
          SELECT

          COUNT(
            DISTINCT customer_id
          )
          as total,

          GROUP_CONCAT(
            DISTINCT business_name
          )
          as names

          FROM sales_history

          WHERE customer_id IN (
            $placeholders
          )

          AND COALESCE(product_id, 0) = ?

          AND sold_boxes > 0

          AND brand=?

          AND presentation=?
          ''',
          [...nearbyCustomers, productId, brand, presentation],
        );

        if (nearbyResult.isNotEmpty) {
          nearbyCount = (nearbyResult.first['total'] as num).toInt();

          nearbySupport = nearbyCount / nearbyCustomers.length;

          final names = nearbyResult.first['names']?.toString() ?? '';

          nearbyNames = names.split(',').take(3).toList();
        }
      }

      String recommendationType = 'habitual';

      String commercialReason = 'Compra recurrente habitual';

      final ownEvidence =
          blendedFrequency >= 0.2 &&
          consistency >= 0.2 &&
          (recentPurchaseVisits > 0 || frequency >= 0.55);

      final territorySignal = ownEvidence ? nearbySupport.clamp(0.0, 1.0) : 0.0;

      final purchaseProbability =
          ((blendedFrequency * 0.45) +
                  (consistency * 0.20) +
                  (dueFactor * 0.20) +
                  (weekdayFactor * 0.10) +
                  (territorySignal * 0.05))
              .clamp(0.0, 1.0);

      final risk = purchaseProbability;

      final priority = (purchaseProbability * 100) + intensity;

      final isMissingCandidate =
          blendedFrequency >= 0.7 && consistency >= 0.7 && dueFactor >= 0.85;

      final isOpportunity =
          nearbyCount >= 3 &&
          nearbySupport >= 0.5 &&
          blendedFrequency >= 0.25 &&
          blendedFrequency <= 0.55 &&
          consistency >= 0.25;

      final isStaleProduct =
          recentVisitCount >= 12 &&
          recentPurchaseVisits == 0 &&
          currentVisitGap >= 6;

      if (isStaleProduct && frequency < 0.15) {
        continue;
      }

      if (isMissingCandidate) {
        recommendationType = 'faltante';

        commercialReason = 'Alta probabilidad hoy por recencia y ciclo';
      } else if (isOpportunity) {
        recommendationType = 'oportunidad';

        commercialReason = 'Compra propia viable con soporte territorial';
      } else if (recentProductVisits.isNotEmpty) {
        commercialReason = 'Buen comportamiento reciente del cliente';
      }

      final dominantFamily = CommercialCatalogService.instance.dominantFamily(
        productId: productId,
        brand: brand,
        presentation: presentation,
      );

      suggestions.add(
        RecommendationItem(
          productName: ProductNameService.fromCatalog(
            productId: productId,
            brand: brand,
            presentation: presentation,
            catalog: catalog,
          ),

          productId: productId,

          suggestedBoxes: normalized,

          frequency: blendedFrequency,

          averageBoxes: averageBoxes,

          priority: priority,

          purchaseVisits: purchaseVisits,

          totalVisits: totalVisits,

          consumptionIntensity: intensity,

          missingRisk: risk,

          purchaseConsistency: consistency,

          recommendationType: recommendationType,

          commercialReason: commercialReason,

          dominantFamily: dominantFamily,

          nearbyCustomers: nearbyCount,

          nearbyNames: nearbyNames,

          isOpportunity: isOpportunity,

          isMissingCandidate: isMissingCandidate,
        ),
      );
    }

    final editableOrder = await _buildEditableOrder(
      customerId: customerId,
      historicalSuggestions: suggestions,
    );

    OrderValidationEngine(
      commercialCatalog: CommercialCatalogService.instance,
    ).validate(editableOrder);

    final editableSuggestions = _recommendationsFromEditableOrder(
      editableOrder: editableOrder,
      historicalSuggestions: suggestions,
      catalog: catalog,
    );

    editableSuggestions.sort(
      (a, b) => ProductCatalogOrderService.compareProductIds(
        a.productId,
        b.productId,
        catalog,
      ),
    );

    return editableSuggestions;
  }

  Future<EditableOrder> _buildEditableOrder({
    required String customerId,
    required List<RecommendationItem> historicalSuggestions,
  }) async {
    final purchaseHistory = await _purchaseHistoryPieces(customerId);
    final estimatedNeeds = historicalSuggestions.map((item) {
      return NeedEstimateItem(
        productId: item.productId,
        productName: item.productName,
        brand: _catalogBrand(item),
        presentation: _catalogPresentation(item),
        suggestedQuantity: item.suggestedBoxes,
        confidence: item.recommendationType,
        frequency: item.frequency,
        averageBought: item.averageBoxes,
      );
    }).toList();
    final promotions = await PromotionRepository.loadPromotions();

    return OrderBuilderEngine(
      commercialCatalog: CommercialCatalogService.instance,
    ).build(
      OrderBuilderInput(
        purchaseHistory: purchaseHistory,
        estimatedNeeds: estimatedNeeds,
        catalogProducts: CommercialCatalogService.instance.products,
        activePromotions: promotions
            .where((promotion) => promotion.active)
            .toList(),
      ),
    );
  }

  Future<List<OrderPurchaseHistoryEntry>> _purchaseHistoryPieces(
    String customerId,
  ) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.rawQuery(
      '''
      SELECT
        COALESCE(product_id, 0) as product_id,
        SUM(sold_boxes) as sold_boxes

      FROM sales_history

      WHERE customer_id = ?
      AND sold_boxes > 0

      GROUP BY COALESCE(product_id, 0)
      ''',
      [customerId],
    );

    final history = <OrderPurchaseHistoryEntry>[];

    for (final row in rows) {
      final productId = ((row['product_id'] ?? 0) as num).toInt();
      final soldBoxes = ((row['sold_boxes'] ?? 0) as num).toDouble();
      final product = CommercialCatalogService.instance.getProduct(productId);

      if (product == null) {
        continue;
      }

      final piecesPerBox = product.piecesPerBox <= 0 ? 1 : product.piecesPerBox;
      final quantityPieces = (soldBoxes * piecesPerBox).round();

      if (quantityPieces <= 0) {
        continue;
      }

      history.add(
        OrderPurchaseHistoryEntry(
          productId: productId,
          quantityPieces: quantityPieces,
        ),
      );
    }

    return history;
  }

  List<RecommendationItem> _recommendationsFromEditableOrder({
    required EditableOrder editableOrder,
    required List<RecommendationItem> historicalSuggestions,
    required Map<int, dynamic> catalog,
  }) {
    final historicalByProductId = {
      for (final item in historicalSuggestions) item.productId: item,
    };

    return editableOrder.lines.map((line) {
      final historical = historicalByProductId[line.productId];
      final product = CommercialCatalogService.instance.getProduct(
        line.productId,
      );
      final piecesPerBox = product == null || product.piecesPerBox <= 0
          ? line.unitSalePieces.toDouble()
          : product.piecesPerBox;
      final suggestedBoxes = piecesPerBox <= 0
          ? line.quantityPieces.toDouble()
          : line.quantityPieces / piecesPerBox;

      if (historical != null) {
        return RecommendationItem(
          productName: historical.productName,
          productId: historical.productId,
          suggestedBoxes: suggestedBoxes,
          frequency: historical.frequency,
          averageBoxes: historical.averageBoxes,
          priority: historical.priority,
          purchaseVisits: historical.purchaseVisits,
          totalVisits: historical.totalVisits,
          consumptionIntensity: historical.consumptionIntensity,
          missingRisk: historical.missingRisk,
          purchaseConsistency: historical.purchaseConsistency,
          recommendationType: historical.recommendationType,
          commercialReason: historical.commercialReason,
          dominantFamily: historical.dominantFamily,
          nearbyCustomers: historical.nearbyCustomers,
          nearbyNames: historical.nearbyNames,
          isOpportunity: historical.isOpportunity,
          isMissingCandidate: historical.isMissingCandidate,
        );
      }

      return RecommendationItem(
        productName: ProductNameService.fromCatalog(
          productId: line.productId,
          brand: line.brand,
          presentation: line.presentation,
          catalog: catalog,
        ),
        productId: line.productId,
        suggestedBoxes: suggestedBoxes,
        frequency: 0,
        averageBoxes: suggestedBoxes,
        priority: 0,
        purchaseVisits: 0,
        totalVisits: 0,
        consumptionIntensity: 0,
        missingRisk: 0,
        purchaseConsistency: 0,
        recommendationType: 'habitual',
        commercialReason: 'Pedido base construido por reglas comerciales',
        dominantFamily: CommercialCatalogService.instance.dominantFamily(
          productId: line.productId,
          brand: line.brand,
          presentation: line.presentation,
        ),
      );
    }).toList();
  }

  String _catalogBrand(RecommendationItem item) {
    return CommercialCatalogService.instance.getBrand(item.productId) ??
        item.dominantFamily;
  }

  String _catalogPresentation(RecommendationItem item) {
    return CommercialCatalogService.instance.getPresentation(item.productId) ??
        '';
  }

  double _preserveHistoricalQuantity(double quantity) {
    if (quantity <= 0) {
      return 0;
    }

    return (quantity * 4).round() / 4;
  }

  DateTime? _parseSaleDate(String raw) {
    final clean = raw.trim();

    if (clean.isEmpty) {
      return null;
    }

    final isoCandidate = clean.replaceFirst(' ', 'T');
    final parsedIso = DateTime.tryParse(isoCandidate);

    if (parsedIso != null) {
      return DateTime(parsedIso.year, parsedIso.month, parsedIso.day);
    }

    final datePart = clean.split(' ').first;
    final slashParts = datePart.split('/');

    if (slashParts.length == 3) {
      final day = int.tryParse(slashParts[0]);
      final month = int.tryParse(slashParts[1]);
      final year = int.tryParse(slashParts[2]);

      if (day != null && month != null && year != null) {
        return DateTime(year, month, day);
      }
    }

    return null;
  }

  double _average(Iterable<double> values) {
    var total = 0.0;
    var count = 0;

    for (final value in values) {
      total += value;
      count++;
    }

    if (count == 0) {
      return 0.0;
    }

    return total / count;
  }

  double _calculateConsistency({
    required List<double> values,
    required double averageBoxes,
  }) {
    if (values.isEmpty || averageBoxes <= 0) {
      return 0.0;
    }

    var variation = 0.0;

    for (final value in values) {
      variation += (value - averageBoxes).abs();
    }

    variation = variation / values.length;

    return (1 - (variation / averageBoxes)).clamp(0.0, 1.0);
  }

  double _sameWeekdayRatio({
    required List<String> dates,
    required int weekday,
  }) {
    if (dates.isEmpty) {
      return 0.0;
    }

    var matches = 0;

    for (final rawDate in dates) {
      final date = _parseSaleDate(rawDate);

      if (date != null && date.weekday == weekday) {
        matches++;
      }
    }

    return matches / dates.length;
  }
}
