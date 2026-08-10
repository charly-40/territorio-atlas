import '../models/commercial_insight.dart';

import '../models/customer_insight.dart';

import '../models/customer_opportunity.dart';

class CommercialInsightService {
  List<CommercialInsight> buildReorderInsights(List<CustomerInsight> insights) {
    return insights.map((item) {
      final frequency = item.avgFrequencyDays.toStringAsFixed(1);

      return CommercialInsight(
        title:
            '${item.brand} '
            '${item.presentation}',

        message:
            'Compra frecuente '
            '(cada $frequency días)',

        priority: item.avgFrequencyDays <= 3 ? 100 : 50,

        type: 'reorder',
      );
    }).toList();
  }

  List<CommercialInsight> buildOpportunityInsights(
    List<CustomerOpportunity> opportunities,
  ) {
    return opportunities.map((item) {
      return CommercialInsight(
        title:
            '${item.brand} '
            '${item.presentation}',

        message:
            '${item.customers} clientes '
            'similares lo manejan',

        priority: item.customers,

        type: 'opportunity',
      );
    }).toList();
  }
}
