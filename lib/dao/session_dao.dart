import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';

class SessionDao {
  static const String kindGuide = 'guide';
  static const String kindTracking = 'tracking';

  final dbHelper = DatabaseHelper.instance;

  Future<Database> get _db async => await dbHelper.database;

  // ================= INSERT SESSION =================

  Future<int> insertSession(
    String startTime, {
    String? name,
    int? route,
    int? frequency,
    String kind = kindTracking,
  }) async {
    final db = await _db;

    return await db.insert('sessions', {
      'name': name,
      'start_time': startTime,
      'end_time': null,
      'route': route,
      'frequency': frequency,
      'kind': kind,
    });
  }
  // ================= CLOSE SESSION =================

  Future<void> closeSession(int id, String endTime) async {
    final db = await _db;

    await db.update(
      'sessions',
      {'end_time': endTime},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
  // ================= GET ACTIVE =================

  Future<Map<String, dynamic>?> getActiveSession({
    int? route,
    int? frequency,
    String kind = kindTracking,
  }) async {
    final db = await _db;
    final hasContext = route != null && frequency != null;

    final result = await db.query(
      'sessions',
      where: hasContext
          ? 'end_time IS NULL AND kind = ? AND route = ? AND frequency = ?'
          : 'end_time IS NULL AND kind = ?',
      whereArgs: hasContext ? [kind, route, frequency] : [kind],
      orderBy: 'start_time DESC',
      limit: 1,
    );

    if (result.isNotEmpty) return result.first;
    return null;
  }

  // ================= GET ALL =================

  Future<List<Map<String, dynamic>>> getSessions({
    int? route,
    int? frequency,
    String? kind,
  }) async {
    final db = await _db;
    final hasContext = route != null && frequency != null;
    final whereParts = <String>[];
    final whereArgs = <Object?>[];

    if (hasContext) {
      whereParts.add('route = ? AND frequency = ?');
      whereArgs.addAll([route, frequency]);
    }

    if (kind != null) {
      whereParts.add('kind = ?');
      whereArgs.add(kind);
    }

    return await db.query(
      'sessions',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'start_time DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getGuideSessions({
    int? route,
    int? frequency,
  }) async {
    return getSessions(route: route, frequency: frequency, kind: kindGuide);
  }

  Future<List<Map<String, dynamic>>> getTrackingSessions({
    int? route,
    int? frequency,
  }) async {
    return getSessions(route: route, frequency: frequency, kind: kindTracking);
  }

  // ================= DELETE =================

  Future<void> deleteSession(int sessionId) async {
    final db = await _db;

    await db.delete('points', where: 'session_id = ?', whereArgs: [sessionId]);
    await db.delete(
      'session_visits',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );

    await db.delete('sessions', where: 'id = ?', whereArgs: [sessionId]);
  }
  // ================= REGISTER VISIT =================

  Future<void> registerVisit(
    int sessionId,
    int clientId,
    String visitTime,
  ) async {
    final db = await _db;

    final existing = await db.query(
      'session_visits',
      where: 'session_id = ? AND client_id = ?',
      whereArgs: [sessionId, clientId],
      limit: 1,
    );

    if (existing.isNotEmpty) return;

    await db.insert('session_visits', {
      'session_id': sessionId,
      'client_id': clientId,
      'visit_time': visitTime,
    });
  }

  // ================= GET VISITED =================

  Future<List<int>> getVisitedClientIds(int sessionId) async {
    final db = await _db;

    final result = await db.query(
      'session_visits',
      where: 'session_id = ?',
      whereArgs: [sessionId],
    );

    return result.map((e) => e['client_id'] as int).toList();
  }

  // ================= ORDERED =================

  Future<List<int>> getVisitedClientsOrdered(int sessionId) async {
    final db = await _db;

    final result = await db.query(
      'session_visits',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'visit_time ASC',
    );

    return result.map((e) => e['client_id'] as int).toList();
  }

  Future<Map<String, dynamic>> exportSession(int sessionId) async {
    final db = await _db;

    final session = await db.query(
      'sessions',
      where: 'id = ?',
      whereArgs: [sessionId],
    );

    final points = await db.query(
      'points',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'timestamp ASC',
    );

    return {'session': session.first, 'points': points};
  }
}
