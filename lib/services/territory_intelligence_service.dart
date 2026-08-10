import 'package:flutter/foundation.dart';

import '../db/database_helper.dart';
import '../models/visit_context.dart';
import '../models/commercial_insight.dart';
import 'commercial_rules_service.dart';
import 'product_name_service.dart';
import 'nearby_customer_service.dart';

class TerritoryIntelligenceService {
  Future<List<CommercialInsight>> getInsights({
    required VisitContext context,
  }) async {
    final localCustomerId = context.customerId;
    final nearbyCustomerService = NearbyCustomerService();

    if (localCustomerId == null) {
      return [];
    }

    final db = await DatabaseHelper.instance.database;

    final customerResult = await db.rawQuery(
      '''
  SELECT
    external_id,
    lat,
    lng

  FROM clients

  WHERE id = ?
  ''',
      [localCustomerId],
    );

    if (customerResult.isEmpty) {
      return [
        CommercialInsight(
          title: 'Sin ERP',

          message: 'Cliente sin external_id',

          priority: 0,

          type: 'error',
        ),
      ];
    }

    final externalId = customerResult.first['external_id']?.toString();
    final lat = (customerResult.first['lat'] as num).toDouble();

    final lng = (customerResult.first['lng'] as num).toDouble();

    debugPrint(
      'LOCAL CLIENT ID: '
      '$localCustomerId',
    );

    debugPrint(
      'ERP EXTERNAL ID: '
      '$externalId',
    );

    if (externalId == null || externalId.isEmpty) {
      return [
        CommercialInsight(
          title: 'Sin ERP',

          message: 'Cliente sin código ERP',

          priority: 0,

          type: 'error',
        ),
      ];
    }

    final debugRows = await db.rawQuery(
      '''
      SELECT COUNT(*) as total
      FROM sales_history
      WHERE customer_id = ?
      ''',
      [externalId],
    );

    debugPrint('$debugRows');

    final result = await db.rawQuery(
      '''
  SELECT
    brand,

    presentation,

    COUNT(*) as purchase_frequency,

    ROUND(
      AVG(total_visit_boxes),
      2
    ) as average_boxes

  FROM (
    SELECT
      brand,

      presentation,

      sale_date,

      SUM(sold_boxes)
        as total_visit_boxes

    FROM sales_history

    WHERE customer_id = ?
    AND sold_boxes > 0

    GROUP BY
      brand,
      presentation,
      sale_date
  )

  GROUP BY
    brand,
    presentation

  HAVING purchase_frequency >= 3

  ORDER BY
    purchase_frequency DESC,
    average_boxes DESC

  LIMIT 10
  ''',
      [externalId],
    );

    if (result.isEmpty) {
      return [
        CommercialInsight(
          title: 'Sin historial',

          message: 'No existe suficiente historial comercial',

          priority: 0,

          type: 'empty',
        ),
      ];
    }

    final insights = <CommercialInsight>[];

    for (final row in result) {
      final brand = row['brand'] ?? '';

      final presentation = row['presentation'] ?? '';

      final frequency = row['purchase_frequency'] ?? 0;

      final average = row['average_boxes'] ?? 0;

      final normalizedAverage = CommercialRulesService.normalizeQuantity(
        brand: brand.toString(),

        presentation: presentation.toString(),

        quantity: (average as num).toDouble(),
      );

      insights.add(
        CommercialInsight(
          title: ProductNameService.format(
            brand: brand.toString(),

            presentation: presentation.toString(),
          ),

          message:
              'Pedido habitual: '
              '$normalizedAverage cajas\n'
              'Comprado en '
              '$frequency visitas',

          priority: frequency is int ? frequency : 0,

          type: 'reorder',
        ),
      );
    }

    final nearbyCustomers = await nearbyCustomerService.getNearbyCustomers(
      lat: lat,
      lng: lng,
    );
    final customerProducts = await db.rawQuery(
      '''
  SELECT DISTINCT
    brand,
    presentation

  FROM sales_history

  WHERE customer_id = ?
  ''',
      [externalId],
    );

    final ownedProducts = customerProducts.map((e) {
      return '${e['brand']}|'
          '${e['presentation']}';
    }).toSet();

    if (nearbyCustomers.isNotEmpty) {
      final placeholders = nearbyCustomers.map((_) => '?').join(',');

      final opportunityResult = await db.rawQuery('''
    SELECT
  brand,

  presentation,

  COUNT(DISTINCT customer_id)
    as nearby_customers,

  GROUP_CONCAT(
    DISTINCT business_name
  ) as nearby_names

FROM sales_history

WHERE customer_id IN (
  $placeholders
)

GROUP BY
  brand,
  presentation

HAVING nearby_customers >= 3

ORDER BY
  nearby_customers DESC

LIMIT 5
    ''', nearbyCustomers);

      for (final row in opportunityResult) {
        final brand = row['brand'] ?? '';

        final presentation = row['presentation'] ?? '';

        final nearbyCount = row['nearby_customers'] ?? 0;

        final nearbyNames = row['nearby_names']?.toString() ?? '';

        final productKey = '$brand|$presentation';

        if (ownedProducts.contains(productKey)) {
          continue;
        }

        insights.add(
          CommercialInsight(
            title: ProductNameService.format(
              brand: brand.toString(),

              presentation: presentation.toString(),
            ),

            message:
                '$nearbyCount clientes '
                'cercanos lo manejan.\n'
                '$nearbyNames',

            priority: nearbyCount is int ? nearbyCount : 0,

            type: 'opportunity',
          ),
        );
      }
    }

    return insights;
  }
}
