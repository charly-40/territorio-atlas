import 'package:sqflite/sqflite.dart';

import 'database_helper.dart';

class DailySalesRepository {
  Future<void> replaceDailySales(List<Map<String, dynamic>> sales) async {
    if (sales.isEmpty) {
      throw Exception('No se encontraron movimientos diarios validos');
    }

    final db = await DatabaseHelper.instance.database;
    final saleDate = sales.first['sale_date'].toString();

    if (saleDate.length < 7) {
      throw Exception('La fecha de venta no tiene un formato valido');
    }

    final now = DateTime.now();
    final currentYearMonth =
        '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}';

    if (!saleDate.startsWith(currentYearMonth)) {
      throw Exception('Solo se permiten importaciones del mes actual');
    }

    await db.transaction((txn) async {
      await txn.delete(
        'daily_sales_cache',
        where: 'sale_date = ?',
        whereArgs: [saleDate],
      );

      final batch = txn.batch();

      for (final sale in sales) {
        if ((sale['sale_date']?.toString() ?? '') != saleDate) {
          throw Exception('La importacion diaria contiene mas de una fecha');
        }

        batch.insert('daily_sales_cache', sale);
      }

      await batch.commit(noResult: true);
    });
  }

  Future<int> totalDailyRows() async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery('''
      SELECT COUNT(*) as total
      FROM daily_sales_cache
    ''');

    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> clearMonth(String yearMonth) async {
    final db = await DatabaseHelper.instance.database;

    await db.delete(
      'daily_sales_cache',
      where: '''
        substr(
          sale_date,
          1,
          7
        ) = ?
      ''',
      whereArgs: [yearMonth],
    );
  }
}
