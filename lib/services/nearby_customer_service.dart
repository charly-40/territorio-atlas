import '../db/database_helper.dart';
import 'operation_context_service.dart';

class NearbyCustomerService {
  Future<List<String>> getNearbyCustomers({
    required double lat,
    required double lng,
    double radius = 0.001,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;

    final contextWhere = route != null && frequency != null
        ? 'AND route = ? AND frequency = ?'
        : '';
    final args = <Object?>[
      lat - radius,
      lat + radius,
      lng - radius,
      lng + radius,
      if (route != null && frequency != null) ...[route, frequency],
    ];

    final result = await db.rawQuery(
      '''
      SELECT external_id

      FROM clients

      WHERE lat BETWEEN ? AND ?
      AND lng BETWEEN ? AND ?
      AND external_id IS NOT NULL
      $contextWhere
      ''',
      args,
    );

    return result.map((e) => e['external_id'].toString()).toList();
  }
}
