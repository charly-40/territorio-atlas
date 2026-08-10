import 'dart:convert';

import 'dart:developer' as developer;

import '../models/promotions/promotion.dart';
import '../models/promotions/promotion_benefit.dart';
import '../models/promotions/promotion_tier.dart';
import '../models/promotions/combo_requirement.dart';

import '../models/promotions/fixed_discount_promotion.dart';
import '../models/promotions/tiered_discount_promotion.dart';
import '../models/promotions/combo_promotion.dart';
import '../models/promotions/gift_promotion.dart';
import '../models/promotions/volume_promotion.dart';

class PromotionParser {
  static const _debugLogsEnabled = true;

  static List<Promotion> parse(String jsonString) {
    final decoded = jsonDecode(_stripJsonComments(jsonString));

    final List promotions = decoded is List ? decoded : decoded['promociones'];

    final parsedPromotions = <Promotion>[];

    for (final promo in promotions) {
      try {
        parsedPromotions.add(_parsePromotion(promo));
      } catch (error, stackTrace) {
        developer.log(
          'promotion skipped during parse file=promotion_parser.dart promo=$promo',
          name: 'PromotionParser',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    final comboPromotions = parsedPromotions
        .whereType<ComboPromotion>()
        .toList();

    _log('parsed promotions=${parsedPromotions.length}');
    _log('combo promotions=${comboPromotions.length}');

    for (final promo in parsedPromotions) {
      _log(
        'promo id=${promo.id} model=${promo.model} type=${promo.runtimeType}',
      );
    }

    return parsedPromotions;
  }

  static Promotion _parsePromotion(Map<String, dynamic> promo) {
    final model = promo['modelo'];
    final normalizedModel = model?.toString().toUpperCase();
    final id = promo['id'];

    _log('parse promotion id=$id model=$model');

    switch (normalizedModel) {
      case 'DESCUENTO_FIJO':
      case 'DESCUENTO_DIRECTO':
      case 'DESCUENTO_POR_CAJA':
        return _parseFixedDiscount(promo);

      case 'DESCUENTO_ESCALONADO':
      case 'ESCALONADO':
        return _parseTieredDiscount(promo);

      case 'COMBO':
        _log('model COMBO enters _parseCombo id=$id');

        return _parseCombo(promo);

      case 'REGALO':
      case 'BONIFICACION':
      case 'BONIFICACIÓN':
        return _parseGift(promo);

      case 'VOLUMEN':
      case 'PROMO_POR_VOLUMEN':
      case 'UTILIDAD_POR_VOLUMEN':
        return _parseVolume(promo);

      default:
        throw Exception('Modelo de promoción no soportado: $model');
    }
  }

  static FixedDiscountPromotion _parseFixedDiscount(
    Map<String, dynamic> promo,
  ) {
    return FixedDiscountPromotion(
      id: promo['id'],
      active: promo['activo'],
      model: promo['modelo'],
      description: promo['descripcion'],

      productIds: _parseProductIds(promo),

      minBoxes: _conditionBoxes(promo),

      benefit: _parseBenefit(promo['beneficio']),
    );
  }

  static TieredDiscountPromotion _parseTieredDiscount(
    Map<String, dynamic> promo,
  ) {
    final tiers = (promo['escalones'] as List)
        .map(
          (tier) => PromotionTier(
            minBoxes: _numberValue(tier['min_cajas'] ?? tier['cajas']),

            discountPerBox: _numberValue(
              tier['descuento_por_caja'] ?? tier['monto'] ?? tier['descuento'],
            ),
          ),
        )
        .toList();

    return TieredDiscountPromotion(
      id: promo['id'],
      active: promo['activo'],
      model: promo['modelo'],
      description: promo['descripcion'],

      productIds: _parseProductIds(promo),

      tiers: tiers,
    );
  }

  static ComboPromotion _parseCombo(Map<String, dynamic> promo) {
    _log('combo parse start id=${promo['id']}');

    final requirements = (promo['requeridos'] as List)
        .map(
          (req) => ComboRequirement(
            productIds: _parseProductIds(req),

            boxes: _numberValue(req['cajas'] ?? req['min_cajas']),
          ),
        )
        .toList();

    final benefit = _parseBenefit(promo['beneficio']);

    final combo = ComboPromotion(
      id: promo['id'],
      active: promo['activo'],
      model: promo['modelo'],
      description: promo['descripcion'],

      requirements: requirements,

      benefit: benefit,
    );

    _log(
      'combo parsed id=${combo.id} active=${combo.active} '
      'requirements=${combo.requirements.length} benefit.amount=${combo.benefit.amount}',
    );

    for (final requirement in combo.requirements) {
      _log(
        'combo requirement id=${combo.id} '
        'productIds=${requirement.productIds} boxes=${requirement.boxes}',
      );
    }

    return combo;
  }

  static GiftPromotion _parseGift(Map<String, dynamic> promo) {
    return GiftPromotion(
      id: promo['id'],
      active: promo['activo'],
      model: promo['modelo'],
      description: promo['descripcion'],

      productIds: _parseProductIds(promo),

      minBoxes: _conditionBoxes(promo),

      benefit: _parseBenefit(promo['beneficio']),
    );
  }

  static VolumePromotion _parseVolume(Map<String, dynamic> promo) {
    return VolumePromotion(
      id: promo['id'],
      active: promo['activo'],
      model: promo['modelo'],
      description: promo['descripcion'],
      productIds: _parseProductIds(promo),
      minBoxes: _conditionBoxes(promo),
      incrementalProfit: _benefitAmount(promo['beneficio']),
    );
  }

  static PromotionBenefit _parseBenefit(Map<String, dynamic> benefit) {
    return PromotionBenefit(
      type: benefit['tipo'],

      amount: _benefitAmount(benefit),

      productId: _intValue(benefit['producto_id'] ?? benefit['id_producto']),

      pieces: benefit['piezas'] != null
          ? _numberValue(benefit['piezas'])
          : null,
    );
  }

  static double _conditionBoxes(Map<String, dynamic> promo) {
    final condition = promo['condicion'];
    if (condition is! Map) return 0;

    final boxes = condition['min_cajas'] ?? condition['cajas'];
    if (boxes is num) return boxes.toDouble();
    return double.tryParse(boxes?.toString() ?? '') ?? 0;
  }

  static double _benefitAmount(Object? benefit) {
    if (benefit is! Map) return 0;

    final amount =
        benefit['monto'] ?? benefit['utilidad'] ?? benefit['ganancia'];
    return _numberValue(amount);
  }

  static int? _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static double _numberValue(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static List<int> _parseProductIds(Map<String, dynamic> source) {
    final ids = <int>{};

    for (final key in [
      'producto_ids',
      'productos',
      'producto_id',
      'id_producto',
      'id_maestro',
      'sku',
    ]) {
      _collectProductIds(source[key], ids);
    }

    return ids.toList();
  }

  static void _collectProductIds(Object? value, Set<int> ids) {
    if (value == null) return;

    if (value is int) {
      ids.add(value);
      return;
    }

    if (value is num) {
      ids.add(value.toInt());
      return;
    }

    if (value is String) {
      final id = int.tryParse(value.trim());
      if (id != null) ids.add(id);
      return;
    }

    if (value is List) {
      for (final item in value) {
        _collectProductIds(item, ids);
      }
      return;
    }

    if (value is Map) {
      for (final key in [
        'producto_id',
        'id_producto',
        'id_maestro',
        'id',
        'sku',
      ]) {
        _collectProductIds(value[key], ids);
      }
    }
  }

  static String _stripJsonComments(String jsonString) {
    return jsonString.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  }

  static void _log(String message) {
    if (!_debugLogsEnabled) {
      return;
    }

    developer.log(message, name: 'PromotionParser');
  }
}
