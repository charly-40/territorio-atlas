import 'dart:developer' as developer;

import '../../models/promotions/promotion.dart';

import '../../models/promotions/combo_promotion.dart';

import '../../models/promotions/fixed_discount_promotion.dart';

import '../../models/promotions/gift_promotion.dart';

import '../../models/promotions/promotion_opportunity.dart';

import '../../models/promotions/tiered_discount_promotion.dart';

import '../../models/promotions/volume_promotion.dart';

import '../commercial_catalog_service.dart';

class PromotionOpportunityEngine {
  static const _debugLogsEnabled = true;

  static List<PromotionOpportunity> evaluate({
    required Map<int, dynamic> catalog,
    required Map<int, double> cart,

    required List<Promotion> promotions,
  }) {
    final opportunities = <PromotionOpportunity>[];
    final normalizedCart = _normalizeCart(cart, catalog, promotions);
    final remainingCart = Map<int, double>.from(normalizedCart);

    _log(
      'evaluate start promotions.length=${promotions.length} '
      'catalog keys count=${catalog.keys.length} '
      'cart contents=$cart normalizedCart=$normalizedCart',
    );

    for (final promo in promotions) {
      if (!promo.active) {
        _log('skip inactive promo=${promo.id}');

        continue;
      }

      final opportunity = _evaluatePromotion(remainingCart, promo, catalog);

      if (opportunity == null) {
        _log('promo returned null promo=${promo.id} model=${promo.model}');

        continue;
      }

      _log(
        'before opportunities.add promo=${promo.id} '
        'missing=${opportunity.missingProducts} '
        'benefit=${opportunity.potentialBenefit}',
      );

      opportunities.add(opportunity);

      final consumed = _consumptionForObtainedPromotion(remainingCart, promo);

      if (consumed.isNotEmpty) {
        _consumeProducts(remainingCart, consumed);

        _log(
          'promo consumed quantities promo=${promo.id} '
          'consumed=$consumed remainingCart=$remainingCart',
        );
      }

      _log(
        'opportunity added promo=${promo.id} '
        'generated opportunities count=${opportunities.length}',
      );
    }

    _log(
      'before return opportunities generated opportunities count=${opportunities.length} '
      'ids=${opportunities.map((opportunity) => opportunity.promotionId).toList()}',
    );

    return opportunities;
  }

  static PromotionOpportunity? _evaluatePromotion(
    Map<int, double> cart,
    Promotion promo,
    Map<int, dynamic> catalog,
  ) {
    if (promo is ComboPromotion) {
      return _evaluateComboOpportunity(cart, promo, catalog);
    }

    if (promo is FixedDiscountPromotion) {
      return _evaluateFixedDiscount(cart, promo, catalog);
    }

    if (promo is TieredDiscountPromotion) {
      return _evaluateTieredDiscount(cart, promo, catalog);
    }

    if (promo is GiftPromotion) {
      return _evaluateGift(cart, promo, catalog);
    }

    if (promo is VolumePromotion) {
      return _evaluateVolume(cart, promo, catalog);
    }

    _log('unsupported parsed promo=${promo.id} model=${promo.model}');

    return null;
  }

  static PromotionOpportunity? _evaluateComboOpportunity(
    Map<int, double> cart,

    ComboPromotion promo,
    Map<int, dynamic> catalog,
  ) {
    final missing = <int, double>{};

    final requirementStates = promo.requirements.map((requirement) {
      final current = _currentBoxesForRequirement(cart, requirement.productIds);

      return _ComboRequirementState(
        productIds: requirement.productIds,
        requiredBoxes: requirement.boxes,
        currentBoxes: current,
      );
    }).toList();

    _log(
      '_evaluateComboOpportunity promo=${promo.id} '
      'requirements=${requirementStates.map((state) => state.toLog()).toList()}',
    );

    final hasParticipation = requirementStates.any(
      (state) => state.currentBoxes > 0,
    );

    _log('hasParticipation=$hasParticipation promo=${promo.id}');

    if (!hasParticipation) {
      _log('return null no participation promo=${promo.id}');

      return null;
    }

    final comboCapacity = _calculateComboCapacity(requirementStates);
    final targetCombos = _calculateTargetCombos(comboCapacity);

    _log(
      'comboCapacity=$comboCapacity targetCombos=$targetCombos '
      'promo=${promo.id}',
    );

    for (final state in requirementStates) {
      final required = state.requiredBoxes * targetCombos;

      _log(
        'missing check promo=${promo.id} productIds=${state.productIds} '
        'current=${state.currentBoxes} required=$required',
      );

      if (state.currentBoxes < required) {
        missing[state.productIds.first] = required - state.currentBoxes;
      }
    }

    _log(
      'missing=$missing missing.isEmpty=${missing.isEmpty} promo=${promo.id}',
    );

    if (missing.isEmpty) {
      final totalBenefit = _calculatePotentialBenefit(
        promo: promo,
        targetCombos: targetCombos,
      );

      return PromotionOpportunity(
        promotionId: promo.id,
        description: promo.description,
        missingProducts: const {},
        potentialBenefit: totalBenefit,
        commercialMessage:
            'Promocion activa en el pedido actual. '
            'Beneficio estimado: \$${totalBenefit.toStringAsFixed(2)}.',
      );
    }

    final totalBenefit = _calculatePotentialBenefit(
      promo: promo,
      targetCombos: targetCombos,
    );

    _log(
      'create opportunity promo=${promo.id} targetCombos=$targetCombos '
      'missing=$missing benefit=$totalBenefit',
    );

    return PromotionOpportunity(
      promotionId: promo.id,

      description: promo.description,

      missingProducts: missing,

      potentialBenefit: totalBenefit,

      commercialMessage: _buildComboMessage(
        missing,
        totalBenefit,
        catalog,
        targetCombos,
      ),
    );
  }

  static PromotionOpportunity? _evaluateFixedDiscount(
    Map<int, double> cart,
    FixedDiscountPromotion promo,
    Map<int, dynamic> catalog,
  ) {
    final current = _currentBoxesForRequirement(cart, promo.productIds);

    if (current <= 0) {
      return null;
    }

    final missing = _missingToReach(promo.productIds, current, promo.minBoxes);
    final benefit = _fixedBenefit(current, promo.benefit.amount);

    if (missing.isEmpty) {
      return PromotionOpportunity(
        promotionId: promo.id,
        description: promo.description,
        missingProducts: const {},
        potentialBenefit: benefit,
        commercialMessage:
            'Beneficio obtenido con ${_formatQuantity(current)} caja(s). '
            'Descuento estimado: \$${benefit.toStringAsFixed(2)}.',
      );
    }

    return PromotionOpportunity(
      promotionId: promo.id,
      description: promo.description,
      missingProducts: missing,
      potentialBenefit: _fixedBenefit(promo.minBoxes, promo.benefit.amount),
      commercialMessage: _buildMissingMessage(
        missing,
        catalog,
        'Agrega lo faltante para activar el descuento.',
      ),
    );
  }

  static PromotionOpportunity? _evaluateTieredDiscount(
    Map<int, double> cart,
    TieredDiscountPromotion promo,
    Map<int, dynamic> catalog,
  ) {
    if (promo.tiers.isEmpty) {
      return null;
    }

    final current = _currentBoxesForRequirement(cart, promo.productIds);

    if (current <= 0) {
      return null;
    }

    final tiers = [...promo.tiers]
      ..sort((a, b) => a.minBoxes.compareTo(b.minBoxes));

    var activeTier = tiers.where((tier) => current >= tier.minBoxes).lastOrNull;

    final nextTier = tiers.where((tier) => current < tier.minBoxes).firstOrNull;

    if (activeTier == null) {
      final firstTier = tiers.first;
      final missing = _missingToReach(
        promo.productIds,
        current,
        firstTier.minBoxes,
      );

      return PromotionOpportunity(
        promotionId: promo.id,
        description: promo.description,
        missingProducts: missing,
        potentialBenefit: firstTier.minBoxes * firstTier.discountPerBox,
        commercialMessage: _buildMissingMessage(
          missing,
          catalog,
          'Agrega lo faltante para activar el primer escalon.',
        ),
      );
    }

    final benefit = current * activeTier.discountPerBox;

    if (nextTier == null) {
      return PromotionOpportunity(
        promotionId: promo.id,
        description: promo.description,
        missingProducts: const {},
        potentialBenefit: benefit,
        commercialMessage:
            'Escalon obtenido con ${_formatQuantity(current)} caja(s). '
            'Descuento estimado: \$${benefit.toStringAsFixed(2)}.',
      );
    }

    final missing = _missingToReach(
      promo.productIds,
      current,
      nextTier.minBoxes,
    );

    return PromotionOpportunity(
      promotionId: promo.id,
      description: promo.description,
      missingProducts: missing,
      potentialBenefit: nextTier.minBoxes * nextTier.discountPerBox,
      commercialMessage:
          'Ya hay un escalon activo por \$${benefit.toStringAsFixed(2)}. '
          '${_buildMissingMessage(missing, catalog, 'Agrega lo faltante para subir al siguiente escalon.')}',
    );
  }

  static PromotionOpportunity? _evaluateGift(
    Map<int, double> cart,
    GiftPromotion promo,
    Map<int, dynamic> catalog,
  ) {
    final current = _currentBoxesForRequirement(cart, promo.productIds);

    if (current <= 0) {
      return null;
    }

    final giftName = promo.benefit.productId == null
        ? 'regalo promocional'
        : _productDisplayName(promo.benefit.productId!, catalog);
    final giftPieces = promo.benefit.pieces == null
        ? ''
        : '${_formatQuantity(promo.benefit.pieces!)} pieza(s) de ';
    final missing = _missingToReach(promo.productIds, current, promo.minBoxes);

    if (missing.isEmpty) {
      final achievedPromotions = _promotionCycles(current, promo.minBoxes);
      final consumedBoxes = achievedPromotions * promo.minBoxes;
      final remainder = current - consumedBoxes;
      final missingForNext = remainder > 0 && promo.minBoxes > 0
          ? promo.minBoxes - remainder
          : 0.0;

      if (missingForNext > 0) {
        final nextMissing = {promo.productIds.first: missingForNext};

        return PromotionOpportunity(
          promotionId: promo.id,
          description: promo.description,
          missingProducts: nextMissing,
          potentialBenefit: promo.benefit.amount,
          commercialMessage:
              'Regalo obtenido: $giftPieces$giftName '
              'con ${_formatQuantity(consumedBoxes)} caja(s). '
              '${_buildMissingMessage(nextMissing, catalog, 'Agrega lo faltante para obtener una promocion adicional.')}',
        );
      }

      return PromotionOpportunity(
        promotionId: promo.id,
        description: promo.description,
        missingProducts: const {},
        potentialBenefit: promo.benefit.amount,
        commercialMessage:
            'Regalo obtenido: $giftPieces$giftName '
            'con ${_formatQuantity(current)} caja(s).',
      );
    }

    return PromotionOpportunity(
      promotionId: promo.id,
      description: promo.description,
      missingProducts: missing,
      potentialBenefit: promo.benefit.amount,
      commercialMessage: _buildMissingMessage(
        missing,
        catalog,
        'Agrega lo faltante para activar el regalo: $giftPieces$giftName.',
      ),
    );
  }

  static PromotionOpportunity? _evaluateVolume(
    Map<int, double> cart,
    VolumePromotion promo,
    Map<int, dynamic> catalog,
  ) {
    final current = _currentBoxesForRequirement(cart, promo.productIds);

    if (current <= 0) {
      return null;
    }

    final missing = _missingToReach(promo.productIds, current, promo.minBoxes);
    final benefit = current * promo.incrementalProfit;

    if (missing.isEmpty) {
      return PromotionOpportunity(
        promotionId: promo.id,
        description: promo.description,
        missingProducts: const {},
        potentialBenefit: benefit,
        commercialMessage:
            'Promocion por volumen obtenida con '
            '${_formatQuantity(current)} caja(s). '
            'Utilidad estimada: \$${benefit.toStringAsFixed(2)}.',
      );
    }

    return PromotionOpportunity(
      promotionId: promo.id,
      description: promo.description,
      missingProducts: missing,
      potentialBenefit: promo.minBoxes * promo.incrementalProfit,
      commercialMessage: _buildMissingMessage(
        missing,
        catalog,
        'Agrega lo faltante para activar la promocion por volumen.',
      ),
    );
  }

  static double _currentBoxesForRequirement(
    Map<int, double> cart,
    List<int> productIds,
  ) {
    return productIds.fold<double>(0, (sum, id) => sum + (cart[id] ?? 0));
  }

  static Map<int, double> _normalizeCart(
    Map<int, double> cart,
    Map<int, dynamic> catalog,
    List<Promotion> promotions,
  ) {
    final normalized = Map<int, double>.from(cart);
    final canonicalPromoProductIds = <String, int>{};

    for (final productIds in _promotionProductGroups(promotions)) {
      for (final promoProductId in productIds) {
        final canonicalName = _commercialProductKey(promoProductId);

        if (canonicalName != null) {
          canonicalPromoProductIds[canonicalName] = promoProductId;
        }
      }
    }

    _log('canonical promo product ids=$canonicalPromoProductIds');

    for (final entry in cart.entries) {
      final canonicalName = _commercialProductKey(entry.key);
      final resolvedId = canonicalName == null
          ? null
          : canonicalPromoProductIds[canonicalName];

      if (resolvedId == null || resolvedId == entry.key) {
        continue;
      }

      normalized[resolvedId] = (normalized[resolvedId] ?? 0) + entry.value;

      _log(
        'cart normalized originalId=${entry.key} canonicalId=$resolvedId '
        'qty=${entry.value}',
      );
    }

    return normalized;
  }

  static Iterable<List<int>> _promotionProductGroups(
    List<Promotion> promotions,
  ) {
    return promotions.expand((promo) {
      if (promo is ComboPromotion) {
        return promo.requirements.map((requirement) => requirement.productIds);
      }

      if (promo is FixedDiscountPromotion) {
        return [promo.productIds];
      }

      if (promo is TieredDiscountPromotion) {
        return [promo.productIds];
      }

      if (promo is GiftPromotion) {
        return [promo.productIds];
      }

      if (promo is VolumePromotion) {
        return [promo.productIds];
      }

      return const <List<int>>[];
    });
  }

  static String _productName(Map<dynamic, dynamic> product) {
    final directName = product['nombre'] ?? product['name'];

    if (directName != null) {
      return directName.toString();
    }

    final brand = (product['marca'] ?? product['brand'] ?? '').toString();
    final presentation =
        (product['presentacion'] ?? product['presentation'] ?? '').toString();

    return '$brand $presentation';
  }

  static String? _commercialProductKey(int productId) {
    final product = CommercialCatalogService.instance.getProduct(productId);

    if (product == null) {
      return null;
    }

    if (product.promotionGroup.isNotEmpty) {
      return 'promotion:${product.promotionGroup}';
    }

    if (product.commercialProfileKey.isNotEmpty) {
      return 'profile:${product.commercialProfileKey}';
    }

    return 'family:${CommercialCatalogService.instance.commercialFamily(brand: product.brand, presentation: product.presentation)}';
  }

  static double _calculateComboCapacity(List<_ComboRequirementState> states) {
    return states
        .where((state) => state.currentBoxes > 0)
        .map((state) => state.currentBoxes / state.requiredBoxes)
        .reduce((currentMin, capacity) {
          return capacity < currentMin ? capacity : currentMin;
        });
  }

  static int _calculateTargetCombos(double comboCapacity) {
    final possibleCombos = comboCapacity.floor();

    return possibleCombos > 0 ? possibleCombos : 1;
  }

  static double _calculatePotentialBenefit({
    required ComboPromotion promo,
    required int targetCombos,
  }) {
    final totalBoxesPerCombo = promo.requirements.fold<double>(
      0,
      (sum, requirement) => sum + requirement.boxes,
    );

    if (promo.benefit.type == 'descuento_por_caja') {
      return targetCombos * totalBoxesPerCombo * promo.benefit.amount;
    }

    return targetCombos * promo.benefit.amount;
  }

  static Map<int, double> _missingToReach(
    List<int> productIds,
    double current,
    double required,
  ) {
    if (productIds.isEmpty || current >= required) {
      return const {};
    }

    return {productIds.first: required - current};
  }

  static double _fixedBenefit(double boxes, double amount) {
    if (amount <= 0) {
      return 0;
    }

    return boxes * amount;
  }

  static Map<int, double> _consumptionForObtainedPromotion(
    Map<int, double> cart,
    Promotion promo,
  ) {
    if (promo is ComboPromotion) {
      return _consumptionForCombo(cart, promo);
    }

    if (promo is FixedDiscountPromotion) {
      final current = _currentBoxesForRequirement(cart, promo.productIds);

      if (current < promo.minBoxes) {
        return const {};
      }

      return _consumptionForProductGroup(cart, promo.productIds, current);
    }

    if (promo is TieredDiscountPromotion) {
      if (promo.tiers.isEmpty) {
        return const {};
      }

      final current = _currentBoxesForRequirement(cart, promo.productIds);
      final hasActiveTier = promo.tiers.any((tier) => current >= tier.minBoxes);

      if (!hasActiveTier) {
        return const {};
      }

      return _consumptionForProductGroup(cart, promo.productIds, current);
    }

    if (promo is GiftPromotion) {
      final current = _currentBoxesForRequirement(cart, promo.productIds);
      final cycles = _promotionCycles(current, promo.minBoxes);

      if (cycles <= 0) {
        return const {};
      }

      return _consumptionForProductGroup(
        cart,
        promo.productIds,
        cycles * promo.minBoxes,
      );
    }

    if (promo is VolumePromotion) {
      final current = _currentBoxesForRequirement(cart, promo.productIds);

      if (current < promo.minBoxes) {
        return const {};
      }

      return _consumptionForProductGroup(cart, promo.productIds, current);
    }

    return const {};
  }

  static Map<int, double> _consumptionForCombo(
    Map<int, double> cart,
    ComboPromotion promo,
  ) {
    final states = promo.requirements.map((requirement) {
      final current = _currentBoxesForRequirement(cart, requirement.productIds);

      return _ComboRequirementState(
        productIds: requirement.productIds,
        requiredBoxes: requirement.boxes,
        currentBoxes: current,
      );
    }).toList();

    if (states.any((state) => state.currentBoxes < state.requiredBoxes)) {
      return const {};
    }

    final cycles = _calculateComboCapacity(states).floor();

    if (cycles <= 0) {
      return const {};
    }

    final consumed = <int, double>{};

    for (final state in states) {
      final groupConsumption = _consumptionForProductGroup(
        cart,
        state.productIds,
        state.requiredBoxes * cycles,
      );

      groupConsumption.forEach((productId, qty) {
        consumed[productId] = (consumed[productId] ?? 0) + qty;
      });
    }

    return consumed;
  }

  static Map<int, double> _consumptionForProductGroup(
    Map<int, double> cart,
    List<int> productIds,
    double quantity,
  ) {
    if (quantity <= 0) {
      return const {};
    }

    var remaining = quantity;
    final consumed = <int, double>{};

    for (final productId in productIds) {
      if (remaining <= 0) {
        break;
      }

      final available = cart[productId] ?? 0;

      if (available <= 0) {
        continue;
      }

      final used = available < remaining ? available : remaining;
      consumed[productId] = used;
      remaining -= used;
    }

    return consumed;
  }

  static void _consumeProducts(
    Map<int, double> cart,
    Map<int, double> consumed,
  ) {
    consumed.forEach((productId, qty) {
      final current = cart[productId] ?? 0;
      final updated = current - qty;

      if (updated <= 0) {
        cart.remove(productId);
      } else {
        cart[productId] = updated;
      }
    });
  }

  static int _promotionCycles(double current, double required) {
    if (required <= 0) {
      return 0;
    }

    return (current / required).floor();
  }

  static void _log(String message) {
    if (!_debugLogsEnabled) {
      return;
    }

    developer.log(message, name: 'PromotionOpportunityEngine');
  }

  static String _buildComboMessage(
    Map<int, double> missing,

    double benefit,

    Map<int, dynamic> catalog,
    int combos,
  ) {
    final buffer = StringBuffer();

    buffer.writeln('Puedes cerrar hasta $combos combo(s).');
    buffer.writeln('Agrega:');

    missing.forEach((productId, qty) {
      final product = catalog[productId];

      final productName = product is Map
          ? _productName(product)
          : 'Producto $productId';

      buffer.writeln(
        '• $qty caja(s) '
        'de $productName',
      );
    });

    buffer.write(
      'para obtener '
      '\$${benefit.toStringAsFixed(2)} '
      'de beneficio',
    );

    return buffer.toString();
  }

  static String _buildMissingMessage(
    Map<int, double> missing,
    Map<int, dynamic> catalog,
    String suffix,
  ) {
    final buffer = StringBuffer();

    buffer.writeln('Falta agregar:');

    missing.forEach((productId, qty) {
      buffer.writeln(
        '- ${_formatQuantity(qty)} caja(s) de '
        '${_productDisplayName(productId, catalog)}',
      );
    });

    buffer.write(suffix);

    return buffer.toString();
  }

  static String _productDisplayName(int productId, Map<int, dynamic> catalog) {
    final product = catalog[productId];

    return product is Map ? _productName(product) : 'Producto $productId';
  }

  static String _formatQuantity(double quantity) {
    if (quantity == quantity.truncateToDouble()) {
      return quantity.toStringAsFixed(0);
    }

    return quantity.toStringAsFixed(2);
  }
}

class _ComboRequirementState {
  final List<int> productIds;

  final double requiredBoxes;

  final double currentBoxes;

  const _ComboRequirementState({
    required this.productIds,
    required this.requiredBoxes,
    required this.currentBoxes,
  });

  String toLog() {
    return 'productIds=$productIds required=$requiredBoxes current=$currentBoxes';
  }
}
