class CommercialReason {
  final String type;
  final int priority;
  final String message;
  final Map<String, Object?> evidence;
  final CommercialReasonTarget target;

  const CommercialReason({
    required this.type,
    required this.priority,
    required this.message,
    required this.evidence,
    required this.target,
  });
}

class CommercialReasonTarget {
  final CommercialReasonTargetType type;
  final int? productId;
  final String? familyId;
  final String? promotionId;
  final String? orderId;
  final String label;

  const CommercialReasonTarget({
    required this.type,
    required this.label,
    this.productId,
    this.familyId,
    this.promotionId,
    this.orderId,
  });
}

enum CommercialReasonTargetType { product, family, promotion, order }

class CommercialReasonTypes {
  static const compraHabitual = 'compra_habitual';
  static const riesgoFaltante = 'riesgo_faltante';
  static const oportunidadPromocion = 'oportunidad_promocion';
  static const clienteVecino = 'cliente_vecino';
  static const altaRotacion = 'alta_rotacion';
  static const bajaRotacion = 'baja_rotacion';
  static const productoNuevo = 'producto_nuevo';
  static const recuperacionCliente = 'recuperacion_cliente';
  static const incrementoSugerido = 'incremento_sugerido';
  static const beneficioEconomico = 'beneficio_economico';

  const CommercialReasonTypes._();
}
