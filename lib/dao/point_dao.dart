import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';

class PointDao {
  final dbHelper = DatabaseHelper.instance;

  Future<Database> get _db async => await dbHelper.database;

  // ================= INSERT POINT =================

  Future<int> insertPoint(
    int sessionId,
    double lat,
    double lng,
    String timestamp,
  ) async {
    final db = await _db;

    return await db.insert('points', {
      'session_id': sessionId,
      'lat': lat,
      'lng': lng,
      'timestamp': timestamp,
    });
  }

  Future<List<Map<String, dynamic>>> getRoutePointsRaw(int sessionId) async {
    final db = await _db;

    return await db.query(
      'points',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'timestamp ASC',
    );
  }
}
