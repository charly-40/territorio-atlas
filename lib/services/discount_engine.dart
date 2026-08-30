import '../models/order_capture.dart';
import 'commercial_context_resolver.dart';
import 'commercial_data_access.dart';

class DiscountEngine {
  final CommercialDataReader _dataAccess;

  const DiscountEngine(this._dataAccess);

  Future<DiscountState> evaluate({
    required CommercialContext context,
    required OrderDraft draft,
  }) async {
    final rows = await _optionalRows('SELECT * FROM VTA_DESCUENTOS');
    return DiscountState(
      sourceRows: rows,
      totalDiscount: 0,
      notes: rows.isEmpty
          ? const [
              '[NO CONFIRMADO] No se encontro configuracion VTA_DESCUENTOS.',
            ]
          : const [
              '[NO CONFIRMADO] Configuracion VTA_DESCUENTOS leida, sin regla de aplicacion confirmada.',
            ],
    );
  }

  Future<PromotionState> evaluatePromotions({
    required CommercialContext context,
    required OrderDraft draft,
  }) async {
    final rows = await _optionalRows('SELECT * FROM VTA_PROMOCIONES');
    return PromotionState(
      sourceRows: rows,
      appliedPromotionFolios: const [],
      notes: rows.isEmpty
          ? const [
              '[NO CONFIRMADO] No se encontro configuracion VTA_PROMOCIONES.',
            ]
          : const [
              '[NO CONFIRMADO] Configuracion VTA_PROMOCIONES leida, sin regla de aplicacion confirmada.',
            ],
    );
  }

  Future<List<Map<String, Object?>>> _optionalRows(String sql) async {
    final dataAccess = _dataAccess;
    if (dataAccess is! CommercialDynamicDataReader) {
      return const [];
    }
    try {
      return await (dataAccess as CommercialDynamicDataReader).selectRows(sql);
    } on CommercialDataAccessException {
      return const [];
    }
  }
}
