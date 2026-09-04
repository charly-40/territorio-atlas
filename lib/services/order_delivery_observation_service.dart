import '../db/database_helper.dart';
import '../models/order_capture.dart';
import 'order_persistence_gateway.dart';

class OrderDeliveryObservationService {
  final DatabaseHelper _dbHelper;

  OrderDeliveryObservationService({DatabaseHelper? dbHelper})
    : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<String> getObservation(PersistedOrderIdentity identity) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'ta_order_delivery_observations',
      columns: const ['observation'],
      where: 'order_series = ? AND order_folio = ? AND visit_folio = ?',
      whereArgs: [
        identity.orderSeries,
        identity.orderFolio,
        identity.visitFolio,
      ],
      limit: 1,
    );

    if (rows.isEmpty) return '';
    return rows.first['observation']?.toString() ?? '';
  }

  Future<void> saveObservation({
    required PersistedOrderReference reference,
    required String clientCode,
    required String addressCode,
    required int? route,
    required int? frequency,
    required String observation,
  }) async {
    final normalizedObservation = observation.trim();
    final normalizedClientCode = clientCode.trim();
    final normalizedAddressCode = addressCode.trim().isEmpty
        ? '1'
        : addressCode.trim();

    if (normalizedClientCode.isEmpty) return;

    if (normalizedObservation.isEmpty) {
      await deleteObservation(reference);
      return;
    }

    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    final existing = await db.query(
      'ta_order_delivery_observations',
      columns: const ['id'],
      where: 'order_series = ? AND order_folio = ? AND visit_folio = ?',
      whereArgs: [
        reference.orderSeries,
        reference.orderFolio,
        reference.visitFolio,
      ],
      limit: 1,
    );

    final values = {
      'order_series': reference.orderSeries,
      'order_folio': reference.orderFolio,
      'visit_folio': reference.visitFolio,
      'external_id': normalizedClientCode,
      'external_branch_id': normalizedAddressCode,
      'route': route,
      'frequency': frequency,
      'observation': normalizedObservation,
      'updated_at': now,
    };

    if (existing.isEmpty) {
      await db.insert('ta_order_delivery_observations', {
        ...values,
        'created_at': now,
      });
      return;
    }

    await db.update(
      'ta_order_delivery_observations',
      values,
      where: 'id = ?',
      whereArgs: [existing.first['id']],
    );
  }

  Future<void> deleteObservation(PersistedOrderReference reference) async {
    final db = await _dbHelper.database;
    await db.delete(
      'ta_order_delivery_observations',
      where: 'order_series = ? AND order_folio = ? AND visit_folio = ?',
      whereArgs: [
        reference.orderSeries,
        reference.orderFolio,
        reference.visitFolio,
      ],
    );
  }
}
