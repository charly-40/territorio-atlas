import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';

class ClientDao {
  final dbHelper = DatabaseHelper.instance;

  Future<Database> get _db async => await dbHelper.database;

  // ================= GET ALL =================

  Future<List<Map<String, dynamic>>> getClients() async {
    final db = await _db;
    return await db.query('clients');
  }

  Future<List<Map<String, dynamic>>> getClientsByOperation({
    required int route,
    required int frequency,
  }) async {
    final db = await _db;

    return await db.query(
      'clients',
      where: 'route = ? AND frequency = ?',
      whereArgs: [route, frequency],
      orderBy: 'route_order ASC',
    );
  }

  // ================= GET ORDERED =================

  Future<List<Map<String, dynamic>>> getOrderedClients() async {
    final db = await _db;

    return await db.rawQuery('''
      SELECT *
      FROM clients
      ORDER BY route ASC, frequency ASC, route_order ASC
    ''');
  }

  Future<List<Map<String, dynamic>>> getOrderedClientsByOperation({
    required int route,
    required int frequency,
  }) async {
    final db = await _db;

    return await db.rawQuery(
      '''
      SELECT *
      FROM clients
      WHERE route = ? AND frequency = ?
      ORDER BY route_order ASC
    ''',
      [route, frequency],
    );
  }

  // ================= GET BY ID =================

  Future<Map<String, dynamic>?> getClientById(int id) async {
    final db = await _db;

    final result = await db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (result.isNotEmpty) return result.first;

    return null;
  }
  // ================= GET BY ROUTE =================

  Future<List<Map<String, dynamic>>> getClientsByRoute(int route) async {
    final db = await _db;

    return await db.query('clients', where: 'route = ?', whereArgs: [route]);
  }

  Future<List<Map<String, dynamic>>> getClientsByRouteAndFrequency(
    int route,
    int frequency,
  ) async {
    final db = await _db;

    return await db.query(
      'clients',
      where: 'route = ? AND frequency = ?',
      whereArgs: [route, frequency],
      orderBy: 'route_order ASC',
    );
  }

  // ================= AUDIT =================

  Future<List<Map<String, dynamic>>> getAuditClients() async {
    final db = await _db;

    return await db.rawQuery('''
      SELECT *,
        CASE
          WHEN external_id IS NULL OR external_id = '' THEN 1
          ELSE 0
        END AS missing_id,

        CASE
          WHEN frequency IS NULL OR frequency = 0 THEN 1
          ELSE 0
        END AS missing_frequency,

        CASE
          WHEN has_fridge = 0
           AND has_display = 0
           AND has_cooler = 0
           AND has_tables = 0
          THEN 1
          ELSE 0
        END AS missing_resources,

        CASE
          WHEN route_order IS NULL THEN 1
          ELSE 0
        END AS missing_order

      FROM clients
      ORDER BY route_order ASC
    ''');
  }

  Future<List<Map<String, dynamic>>> getAuditClientsByOperation({
    required int route,
    required int frequency,
  }) async {
    final db = await _db;

    return await db.rawQuery(
      '''
      SELECT *,
        CASE
          WHEN external_id IS NULL OR external_id = '' THEN 1
          ELSE 0
        END AS missing_id,

        CASE
          WHEN frequency IS NULL OR frequency = 0 THEN 1
          ELSE 0
        END AS missing_frequency,

        CASE
          WHEN has_fridge = 0
           AND has_display = 0
           AND has_cooler = 0
           AND has_tables = 0
          THEN 1
          ELSE 0
        END AS missing_resources,

        CASE
          WHEN route_order IS NULL THEN 1
          ELSE 0
        END AS missing_order

      FROM clients
      WHERE route = ? AND frequency = ?
      ORDER BY route_order ASC
    ''',
      [route, frequency],
    );
  }
  
  // ================= EXPORT =================

  Future<List<Map<String, dynamic>>> getClientsForGeneralExport() async {
    final db = await _db;

    return await db.query(
      'clients',
      columns: [
        'external_id',
        'business_name',
        'colonia',
        'lat',
        'lng',
        'frequency',
        'route_order',
      ],
      orderBy: 'route ASC, frequency ASC, route_order ASC',
    );
  }

  Future<List<Map<String, dynamic>>> getClientsForGeneralExportByOperation({
    required int route,
    required int frequency,
  }) async {
    final db = await _db;

    return await db.query(
      'clients',
      columns: [
        'external_id',
        'business_name',
        'colonia',
        'lat',
        'lng',
        'frequency',
        'route_order',
      ],
      where: 'route = ? AND frequency = ?',
      whereArgs: [route, frequency],
      orderBy: 'route_order ASC',
    );
  }

  // ================= DELETE ALL =================

  Future<void> deleteAllClients() async {
    final db = await _db;
    await db.delete('clients');
  }
}
