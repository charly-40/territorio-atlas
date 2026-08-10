import 'package:tracker_osm/dao/tracking_dao.dart';
import '../db/database_helper.dart';

class DailyTrackingService {
  /// Marca cliente como visitado en modo seguimiento
  static Future<void> markVisited({
    required int frequency,
    required int clientId,
  }) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);

    await TrackingDao().markClientVisitedDaily(
      today,
      frequency,
      clientId,
    );
  }

  /// Obtiene clientes visitados hoy por frecuencia
  static Future<List<int>> getVisitedToday({required int frequency}) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);

    return await TrackingDao().getVisitedClientsByDate(
      today,
      frequency,
    );
  }

  /// Limpia todas las visitas diarias registradas
  static Future<void> clearDailyTracking() async {
    await DatabaseHelper.instance.clearDailyTracking();
  }
}
