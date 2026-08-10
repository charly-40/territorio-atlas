import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';

class SalesHistoryRepository {
  Future<void> replaceSalesBatch(List<Map<String, dynamic>> sales) async {
    final db = await DatabaseHelper.instance.database;

    await db.transaction((txn) async {
      await txn.delete('sales_history');

      final batch = txn.batch();

      for (final sale in sales) {
        batch.insert('sales_history', sale);
      }

      await batch.commit(noResult: true);
    });
  }

  Future<int> totalSalesRows() async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery('''
      SELECT COUNT(*) as total
      FROM sales_history
    ''');

    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> replaceMonthSales({
    required String yearMonth,
    required List<Map<String, dynamic>> sales,
  }) async {
    final db = await DatabaseHelper.instance.database;

    await db.transaction((txn) async {
      await txn.delete(
        'sales_history',
        where: 'year_month = ?',
        whereArgs: [yearMonth],
      );

      final batch = txn.batch();

      for (final sale in sales) {
        batch.insert('sales_history', sale);
      }

      await batch.commit(noResult: true);
    });
  }
}
