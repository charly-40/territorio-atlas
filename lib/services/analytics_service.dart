import '../db/database_helper.dart';

class AnalyticsService {
  Future<List<Map<String, dynamic>>> getCustomerActiveProducts(
    int customerId,
  ) async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery(
      '''
      SELECT
        brand,

        presentation,

        ROUND(
          SUM(sold_boxes),
          2
        ) as total_boxes,

        COUNT(
          DISTINCT date(sale_date)
        ) as purchases,

        MAX(date(sale_date))
          as last_purchase,

        ROUND(
          julianday('now') -
          julianday(
            MAX(date(sale_date))
          ),
          0
        ) as days_since_last_purchase,

        ROUND(
          (
            julianday(
              MAX(date(sale_date))
            ) -
            julianday(
              MIN(date(sale_date))
            )
          ) /
          (
            COUNT(
              DISTINCT date(sale_date)
            ) - 1
          ),
          1
        ) as avg_frequency_days

      FROM sales_history

      WHERE customer_id = ?

      GROUP BY
        brand,
        presentation

      HAVING purchases >= 3

      ORDER BY
        total_boxes DESC
      ''',
      [customerId],
    );

    return result;
  }
}
