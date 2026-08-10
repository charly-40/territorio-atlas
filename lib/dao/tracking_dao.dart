import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';

class TrackingDao {
  final dbHelper = DatabaseHelper.instance;
  Future<Database> get _db async => await dbHelper.database;

  Future<void> markClientVisitedDaily(
      String date, int frequency, int clientId) async {
    final db = await _db;

    await db.insert(
      'daily_route_tracking',
      {
        'date': date,
        'frequency': frequency,
        'client_id': clientId,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<List<int>> getVisitedClientsByDate(
      String date, int frequency) async {
    final db = await _db;

    final result = await db.query(
      'daily_route_tracking',
      where: 'date = ? AND frequency = ?',
      whereArgs: [date, frequency],
    );

    return result.map((e) => e['client_id'] as int).toList();
  }
}