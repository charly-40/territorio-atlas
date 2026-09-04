import '../db/database_helper.dart';

class TaClientObservationService {
  final DatabaseHelper _dbHelper;

  TaClientObservationService({DatabaseHelper? dbHelper})
    : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<String> getObservation({
    required String? externalId,
    required String? externalBranchId,
  }) async {
    final identity = _normalizeIdentity(externalId, externalBranchId);
    if (identity == null) return '';

    final db = await _dbHelper.database;
    final rows = await db.query(
      'ta_client_observations',
      columns: const ['observation'],
      where: 'external_id = ? AND external_branch_id = ?',
      whereArgs: [identity.externalId, identity.externalBranchId],
      limit: 1,
    );

    if (rows.isEmpty) return '';
    return rows.first['observation']?.toString() ?? '';
  }

  Future<void> saveObservation({
    required String? externalId,
    required String? externalBranchId,
    required String observation,
  }) async {
    final identity = _normalizeIdentity(externalId, externalBranchId);
    if (identity == null) return;

    final normalizedObservation = observation.trim();
    if (normalizedObservation.isEmpty) {
      await deleteObservation(
        externalId: identity.externalId,
        externalBranchId: identity.externalBranchId,
      );
      return;
    }

    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final existing = await db.query(
      'ta_client_observations',
      columns: const ['id'],
      where: 'external_id = ? AND external_branch_id = ?',
      whereArgs: [identity.externalId, identity.externalBranchId],
      limit: 1,
    );

    if (existing.isEmpty) {
      await db.insert('ta_client_observations', {
        'external_id': identity.externalId,
        'external_branch_id': identity.externalBranchId,
        'observation': normalizedObservation,
        'created_at': now,
        'updated_at': now,
      });
      return;
    }

    await db.update(
      'ta_client_observations',
      {
        'observation': normalizedObservation,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [existing.first['id']],
    );
  }

  Future<void> deleteObservation({
    required String? externalId,
    required String? externalBranchId,
  }) async {
    final identity = _normalizeIdentity(externalId, externalBranchId);
    if (identity == null) return;

    final db = await _dbHelper.database;
    await db.delete(
      'ta_client_observations',
      where: 'external_id = ? AND external_branch_id = ?',
      whereArgs: [identity.externalId, identity.externalBranchId],
    );
  }

  _TaClientIdentity? _normalizeIdentity(
    String? externalId,
    String? externalBranchId,
  ) {
    final normalizedExternalId = externalId?.trim();
    if (normalizedExternalId == null || normalizedExternalId.isEmpty) {
      return null;
    }

    final normalizedBranchId = externalBranchId?.trim();
    return _TaClientIdentity(
      externalId: normalizedExternalId,
      externalBranchId: normalizedBranchId == null || normalizedBranchId.isEmpty
          ? '1'
          : normalizedBranchId,
    );
  }
}

class _TaClientIdentity {
  final String externalId;
  final String externalBranchId;

  const _TaClientIdentity({
    required this.externalId,
    required this.externalBranchId,
  });
}
