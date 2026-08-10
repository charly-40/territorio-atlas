import '../models/customer_insight.dart';

class CustomerInsightFormatter {
  static bool isLate(CustomerInsight insight) {
    final delay = insight.delayDays;

    return delay > 1;
  }

  static bool isRelevant(CustomerInsight insight) {
    final delay = insight.delayDays;

    return delay >= -1;
  }

  static String buildLastPurchaseMessage(CustomerInsight insight) {
    final days = insight.daysSinceLastPurchase.toInt();

    final delay = insight.delayDays.toInt();

    if (delay >= 3) {
      return 'Ya se pasó $delay días';
    }

    if (delay >= 0) {
      return 'Ya toca pedido';
    }

    return 'Último pedido hace $days días';
  }
}
