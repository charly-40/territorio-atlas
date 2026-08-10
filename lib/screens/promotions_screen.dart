import 'package:flutter/material.dart';

import '../models/promotions/combo_promotion.dart';
import '../models/promotions/fixed_discount_promotion.dart';
import '../models/promotions/gift_promotion.dart';
import '../models/promotions/promotion.dart';
import '../models/promotions/tiered_discount_promotion.dart';
import '../models/promotions/volume_promotion.dart';
import '../services/product_catalog_service.dart';
import '../services/product_name_service.dart';
import '../services/promotions/promotion_repository.dart';

class PromotionsScreen extends StatefulWidget {
  const PromotionsScreen({super.key});

  @override
  State<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends State<PromotionsScreen> {
  List<Promotion> promotions = [];
  List<_PromotionDisplayModel> displayPromotions = [];
  Map<int, dynamic> catalog = {};
  _CatalogResolver catalogResolver = _CatalogResolver.empty();
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await PromotionRepository.loadPromotions();
      final catalogList = await ProductCatalogService().loadCatalog();
      final resolver = _CatalogResolver(catalogList);
      if (!mounted) return;

      setState(() {
        promotions = result.where((promotion) => promotion.active).toList();
        catalogResolver = resolver;
        catalog = resolver.productsById;
        displayPromotions = _buildDisplayPromotions(promotions);
        loading = false;
      });
    } catch (error) {
      debugPrint('PromotionsScreen.load error: $error');
      if (!mounted) return;

      setState(() {
        promotions = [];
        displayPromotions = [];
        catalog = {};
        catalogResolver = _CatalogResolver.empty();
        loading = false;
      });
    }
  }

  List<_PromotionDisplayModel> _buildDisplayPromotions(
    List<Promotion> activePromotions,
  ) {
    final models = activePromotions.expand(_displayModelsFor).toList();
    final bySignature = <String, _PromotionDisplayModel>{};

    for (final model in models) {
      bySignature.putIfAbsent(model.signature, () => model);
    }

    return bySignature.values.toList();
  }

  List<_PromotionDisplayModel> _displayModelsFor(Promotion promotion) {
    if (promotion is TieredDiscountPromotion) {
      final tiers = [...promotion.tiers]
        ..sort((a, b) => a.minBoxes.compareTo(b.minBoxes));

      return tiers
          .map(
            (tier) => _displayModelFor(
              promotion,
              boxesOverride: tier.minBoxes,
              discountPerBoxOverride: tier.discountPerBox,
            ),
          )
          .toList();
    }

    return [_displayModelFor(promotion)];
  }

  _PromotionDisplayModel _displayModelFor(
    Promotion promotion, {
    double? boxesOverride,
    double? discountPerBoxOverride,
  }) {
    final products = _resolvedProducts(promotion);
    final giftProduct = _benefitProduct(promotion);
    final mechanic = _mechanicFor(promotion, giftProduct);
    final title = _commercialTitle(promotion, products);
    final requirement = boxesOverride == null
        ? _requirementLabel(promotion)
        : _boxesLabel(boxesOverride);
    final benefit = discountPerBoxOverride == null
        ? _benefitLabel(promotion)
        : _benefitAmountLabel(discountPerBoxOverride);

    return _PromotionDisplayModel(
      promotion: promotion,
      mechanic: discountPerBoxOverride == null
          ? mechanic
          : _PromotionMechanic.directDiscount,
      title: title,
      requirementLabel: requirement,
      benefitLabel: benefit,
      products: products,
      giftProduct: giftProduct,
      boxesOverride: boxesOverride,
      discountPerBoxOverride: discountPerBoxOverride,
      signature: _promotionSignature(promotion, title, requirement, benefit),
    );
  }

  _PromotionMechanic _mechanicFor(
    Promotion promotion,
    _ResolvedProduct? giftProduct,
  ) {
    if (promotion is TieredDiscountPromotion) {
      return _PromotionMechanic.tieredDiscount;
    }
    if (promotion is VolumePromotion) return _PromotionMechanic.volumeProfit;
    if (promotion is ComboPromotion) return _PromotionMechanic.combo;
    if (promotion is GiftPromotion && giftProduct != null) {
      return _PromotionMechanic.gift;
    }
    if (promotion is GiftPromotion) return _PromotionMechanic.bonus;
    if (promotion is FixedDiscountPromotion) {
      return _PromotionMechanic.directDiscount;
    }

    return _PromotionMechanic.unknown;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Promociones vigentes')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : displayPromotions.isEmpty
          ? const Center(child: Text('No hay promociones vigentes.'))
          : ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: displayPromotions.length,
              itemBuilder: (context, index) {
                final display = displayPromotions[index];

                return _PromotionCard(
                  promotion: display.promotion,
                  productLabel: display.title,
                  requirementLabel: display.requirementLabel,
                  benefitLabel: display.benefitLabel,
                  onTap: () => _openPromotionDetail(display),
                );
              },
            ),
    );
  }

  void _openPromotionDetail(_PromotionDisplayModel display) {
    final promotion = display.promotion;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFFF7F8F3),
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (context, controller) {
            final outcome = _commercialOutcome(display);
            final giftOutcome = _giftOutcome(display);

            return ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 26),
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD9E0D3),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _BenefitHero(
                  benefitLabel: giftOutcome?.heroLabel ?? outcome.heroLabel,
                  productLabel: display.title,
                  description: promotion.description,
                ),
                const SizedBox(height: 12),
                if (giftOutcome != null)
                  _GiftOutcomePanel(outcome: giftOutcome)
                else
                  _OutcomePanel(outcome: outcome),
                const SizedBox(height: 12),
                _CompactChips(chips: _commercialChips(display, outcome)),
                const SizedBox(height: 18),
                const SizedBox(height: 10),
                _DetailSection(
                  title: 'Productos incluidos',
                  rows: _productRows(display),
                ),
                const SizedBox(height: 10),
                _DetailSection(title: 'Reglas', rows: _ruleRows(display)),
                const SizedBox(height: 10),
                _DetailSection(
                  title: 'Calculo comercial',
                  rows: _commercialRows(display),
                ),
              ],
            );
          },
        );
      },
    );
  }

  List<_ResolvedProduct> _resolvedProducts(Promotion promotion) {
    return _productIds(
      promotion,
    ).map(catalogResolver.resolve).whereType<_ResolvedProduct>().toList();
  }

  String _commercialTitle(
    Promotion promotion,
    List<_ResolvedProduct> products,
  ) {
    final descriptionTitle = _cleanPromotionDescription(promotion.description);

    if (products.isEmpty) {
      return descriptionTitle.isNotEmpty
          ? descriptionTitle
          : 'Promocion vigente';
    }

    if (products.length == 1) return products.first.commercialName;

    final brands = products
        .map((product) => product.brand)
        .where(_notEmpty)
        .toSet();
    final families = products
        .map((product) => product.family)
        .where(_notEmpty)
        .toSet();
    final presentations = products
        .map((product) => product.presentation)
        .where(_notEmpty)
        .toSet();

    if (brands.length == 1 && presentations.length == 1) {
      final familyLabel = families.length == 1 ? '${families.first} ' : '';
      return '${brands.first} $familyLabel${presentations.first}'.trim();
    }

    if (brands.length == 1) {
      final familyLabel = families.length == 1 ? ' ${families.first}' : '';
      return '${brands.first}$familyLabel sabores'.trim();
    }

    if (descriptionTitle.isNotEmpty) return descriptionTitle;

    return 'Combo comercial';
  }

  String _cleanPromotionDescription(String description) {
    final cleaned = description
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (cleaned.isEmpty) return '';

    return cleaned;
  }

  bool _notEmpty(String value) => value.trim().isNotEmpty;

  String _promotionSignature(
    Promotion promotion,
    String title,
    String requirement,
    String benefit,
  ) {
    final ruleSignature = _ruleRowsForPromotion(
      promotion,
    ).map((row) => '${row.label}:${row.value}').join('|');

    return [
      _normalizeText(title),
      promotion.model,
      requirement,
      benefit,
      ruleSignature,
    ].join('::');
  }

  String _normalizeText(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String _requirementLabel(Promotion promotion) {
    if (promotion is FixedDiscountPromotion) {
      return _boxesLabel(promotion.minBoxes);
    }

    if (promotion is GiftPromotion) {
      return _boxesLabel(promotion.minBoxes);
    }

    if (promotion is TieredDiscountPromotion) {
      if (promotion.tiers.isEmpty) return 'Escala';
      return _boxesLabel(promotion.tiers.first.minBoxes);
    }

    if (promotion is ComboPromotion) {
      final boxes = promotion.requirements.fold<double>(
        0,
        (total, req) => total + req.boxes,
      );
      return 'Compra ${_formatNumber(boxes)}';
    }

    return 'Vigente';
  }

  String _benefitLabel(Promotion promotion) {
    if (promotion is FixedDiscountPromotion) {
      return _benefitAmountLabel(promotion.benefit.amount);
    }

    if (promotion is TieredDiscountPromotion) {
      if (promotion.tiers.isEmpty) return 'Descuento';
      return _benefitAmountLabel(_bestTierDiscount(promotion));
    }

    if (promotion is GiftPromotion) {
      return _giftLabel(promotion.benefit.pieces);
    }

    if (promotion is VolumePromotion) {
      return '+\$${promotion.incrementalProfit.toStringAsFixed(0)} utilidad';
    }

    if (promotion is ComboPromotion) {
      final pieces = promotion.benefit.pieces;
      if (pieces != null && pieces > 0) return _giftLabel(pieces);
      if (promotion.benefit.amount > 0) {
        return '+\$${promotion.benefit.amount.toStringAsFixed(0)} utilidad';
      }
      return 'Regalo';
    }

    return 'Beneficio';
  }

  _CommercialOutcome _commercialOutcome(_PromotionDisplayModel display) {
    final promotion = display.promotion;
    final ids = _productIds(promotion);
    final firstProduct = ids.isEmpty ? null : _productData(ids.first);
    final boxPrice = _number(firstProduct?['precio_caja']);
    final publicBoxPrice = _number(firstProduct?['precio_reventa']);
    final piecesPerBox = _number(firstProduct?['piezas_caja'], fallback: 1);
    final boxes = _requiredBoxesForDisplay(display);
    final paidPieces = boxes * piecesPerBox;
    final bonusPieces = promotion is GiftPromotion
        ? 0.0
        : _bonusPieces(promotion);
    final base = _baseAmountForDisplay(display);
    final cashSaving = _cashSavingAmountForDisplay(display);
    final absorbedCost = _absorbedCost(promotion, boxPrice);
    final bonusSaving = absorbedCost;
    final saving = cashSaving + bonusSaving;
    final before = base + bonusSaving;
    final finalPieces = paidPieces + bonusPieces;
    final pays = (base - cashSaving).clamp(0, double.infinity).toDouble();
    final finalUnit = finalPieces <= 0 ? 0.0 : pays / finalPieces;
    final publicUnit = piecesPerBox <= 0 ? 0.0 : publicBoxPrice / piecesPerBox;
    final totalGain = publicUnit <= 0 ? 0.0 : (publicUnit * finalPieces) - pays;

    return _CommercialOutcome(
      summaryText: _outcomeSummaryText(display, saving),
      heroLabel: _heroResultLabel(promotion, saving, totalGain),
      before: before,
      pays: pays,
      saving: saving,
      absorbedCost: absorbedCost,
      finalUnit: finalUnit,
      saleUnit: publicUnit,
      totalGain: totalGain + _volumeProfit(promotion),
      boxes: boxes,
      pieces: finalPieces,
    );
  }

  String _outcomeSummaryText(_PromotionDisplayModel display, double saving) {
    final boxes = _requiredBoxesForDisplay(display);
    final promotion = display.promotion;

    if (promotion is ComboPromotion) {
      return 'Este paquete de ${_formatNumber(boxes)} cajas deja \$${saving.toStringAsFixed(2)} extras a su utilidad total.';
    }

    if (promotion is VolumePromotion) {
      return 'En la compra de ${_formatNumber(boxes)} cajas agregas \$${promotion.incrementalProfit.toStringAsFixed(2)} a tu utilidad total.';
    }

    return 'En la compra de ${_formatNumber(boxes)} caja${boxes == 1 ? '' : 's'} obtienes \$${saving.toStringAsFixed(2)} de descuento.';
  }

  _GiftOutcome? _giftOutcome(_PromotionDisplayModel display) {
    final promotion = display.promotion;
    if (promotion is! GiftPromotion) return null;

    final giftPieces = promotion.benefit.pieces ?? 0;
    final giftProduct =
        display.giftProduct ??
        (promotion.productIds.isEmpty
            ? null
            : catalogResolver.resolve(promotion.productIds.first));
    final giftData = giftProduct?.data;
    final piecesPerBox = _number(giftData?['piezas_caja'], fallback: 1);
    final publicBoxPrice = _number(giftData?['precio_reventa']);
    final publicUnitPrice = piecesPerBox <= 0
        ? 0
        : publicBoxPrice / piecesPerBox;
    final commercialValue = publicUnitPrice * giftPieces;

    return _GiftOutcome(
      heroLabel: _giftLabel(giftPieces),
      giftPieces: giftPieces,
      commercialValue: commercialValue,
      potentialProfit: commercialValue,
      requiredBoxes: promotion.minBoxes,
      giftProductLabel: giftProduct?.commercialName ?? 'Producto bonificado',
      boxEquivalentLabel: _giftBoxEquivalentLabel(giftPieces, piecesPerBox),
    );
  }

  double _baseAmount(Promotion promotion) {
    if (promotion is ComboPromotion) {
      return promotion.requirements.fold<double>(0, (total, requirement) {
        final productId = requirement.productIds.isEmpty
            ? null
            : requirement.productIds.first;
        final product = productId == null ? null : _productData(productId);
        return total + (_number(product?['precio_caja']) * requirement.boxes);
      });
    }

    final ids = _productIds(promotion);
    final firstProduct = ids.isEmpty ? null : _productData(ids.first);
    return _number(firstProduct?['precio_caja']) * _requiredBoxes(promotion);
  }

  double _baseAmountForDisplay(_PromotionDisplayModel display) {
    final promotion = display.promotion;
    if (promotion is ComboPromotion) return _baseAmount(promotion);

    final ids = _productIds(promotion);
    final firstProduct = ids.isEmpty ? null : _productData(ids.first);
    return _number(firstProduct?['precio_caja']) *
        _requiredBoxesForDisplay(display);
  }

  double _requiredBoxesForDisplay(_PromotionDisplayModel display) {
    return display.boxesOverride ?? _requiredBoxes(display.promotion);
  }

  double _cashSavingAmountForDisplay(_PromotionDisplayModel display) {
    final discount = display.discountPerBoxOverride;
    if (discount != null) {
      return discount * _requiredBoxesForDisplay(display);
    }

    return _cashSavingAmount(display.promotion);
  }

  double _cashSavingAmount(Promotion promotion) {
    if (promotion is FixedDiscountPromotion) {
      return promotion.benefit.amount * promotion.minBoxes;
    }

    if (promotion is TieredDiscountPromotion) {
      if (promotion.tiers.isEmpty) return 0;
      final tier = promotion.tiers.reduce(
        (best, current) =>
            current.discountPerBox > best.discountPerBox ? current : best,
      );
      return tier.discountPerBox * tier.minBoxes;
    }

    if (promotion is ComboPromotion && promotion.benefit.amount > 0) {
      return promotion.benefit.amount;
    }

    return 0;
  }

  double _bestTierDiscount(TieredDiscountPromotion promotion) {
    if (promotion.tiers.isEmpty) return 0;
    return promotion.tiers
        .map((tier) => tier.discountPerBox)
        .reduce((best, current) => current > best ? current : best);
  }

  double _absorbedCost(Promotion promotion, double primaryBoxPrice) {
    final bonusPieces = _bonusPieces(promotion);
    if (bonusPieces <= 0) return 0;

    final giftProduct = _benefitProduct(promotion);
    if (giftProduct != null) {
      final boxPrice = _number(giftProduct.data['precio_caja']);
      final pieces = _number(giftProduct.data['piezas_caja'], fallback: 1);
      final unitPrice = pieces <= 0 ? 0 : boxPrice / pieces;
      return unitPrice * bonusPieces;
    }

    return _unitPrice(primaryBoxPrice, promotion) * bonusPieces;
  }

  double _volumeProfit(Promotion promotion) {
    if (promotion is VolumePromotion) return promotion.incrementalProfit;
    return 0;
  }

  double _unitPrice(double boxPrice, Promotion promotion) {
    final ids = _productIds(promotion);
    final firstProduct = ids.isEmpty ? null : _productData(ids.first);
    final pieces = _number(firstProduct?['piezas_caja'], fallback: 1);
    return pieces <= 0 ? 0 : boxPrice / pieces;
  }

  double _bonusPieces(Promotion promotion) {
    if (promotion is GiftPromotion) return promotion.benefit.pieces ?? 0;
    if (promotion is ComboPromotion) return promotion.benefit.pieces ?? 0;
    return 0;
  }

  _ResolvedProduct? _benefitProduct(Promotion promotion) {
    final productId = switch (promotion) {
      GiftPromotion() => promotion.benefit.productId,
      ComboPromotion() => promotion.benefit.productId,
      _ => null,
    };

    if (productId == null) return null;
    return catalogResolver.resolve(productId);
  }

  double _requiredBoxes(Promotion promotion) {
    if (promotion is FixedDiscountPromotion) return promotion.minBoxes;
    if (promotion is GiftPromotion) return promotion.minBoxes;
    if (promotion is TieredDiscountPromotion) {
      if (promotion.tiers.isEmpty) return 0;
      return promotion.tiers
          .map((tier) => tier.minBoxes)
          .reduce((best, current) => current > best ? current : best);
    }
    if (promotion is ComboPromotion) {
      return promotion.requirements.fold<double>(
        0,
        (total, req) => total + req.boxes,
      );
    }

    if (promotion is VolumePromotion) return promotion.minBoxes;

    return 0;
  }

  String _heroResultLabel(
    Promotion promotion,
    double saving,
    double totalGain,
  ) {
    final bonusPieces = _bonusPieces(promotion);
    if (bonusPieces > 0) return _giftLabel(bonusPieces);
    if (promotion is VolumePromotion && promotion.incrementalProfit > 0) {
      return '+\$${promotion.incrementalProfit.toStringAsFixed(0)} utilidad';
    }
    if (saving > 0) return '\$${saving.toStringAsFixed(0)} ahorro';
    if (totalGain > 0) return '+\$${totalGain.toStringAsFixed(0)} ganancia';
    return _benefitLabel(promotion);
  }

  List<String> _commercialChips(
    _PromotionDisplayModel display,
    _CommercialOutcome outcome,
  ) {
    final mechanicLabel = switch (display.mechanic) {
      _PromotionMechanic.tieredDiscount => 'Escalonada',
      _PromotionMechanic.bonus => 'Bonificacion',
      _PromotionMechanic.gift => 'Regalo',
      _PromotionMechanic.combo => 'Combo',
      _PromotionMechanic.volumeProfit => 'Volumen',
      _PromotionMechanic.directDiscount => 'Caja completa',
      _PromotionMechanic.unknown => 'Vigente',
    };

    return [
      '${_formatNumber(outcome.pieces)} piezas',
      _boxesLabel(outcome.boxes),
      'Vigente',
      mechanicLabel,
    ];
  }

  List<_DetailRow> _productRows(_PromotionDisplayModel display) {
    final promotion = display.promotion;
    final ids = _productIds(promotion);
    final rows = ids.map((id) {
      final product = _productData(id);
      return _DetailRow(_productName(id), _priceSummary(product));
    }).toList();

    final gift = display.giftProduct;
    if (gift != null) {
      rows.add(_DetailRow('Regalo', gift.commercialName));
    }

    if (rows.isEmpty) {
      return const [_DetailRow('Productos', 'Promocion comercial')];
    }

    return rows;
  }

  List<_DetailRow> _ruleRows(_PromotionDisplayModel display) {
    if (display.discountPerBoxOverride != null) {
      return [
        _DetailRow(
          'Compra requerida',
          _boxesLabel(_requiredBoxesForDisplay(display)),
        ),
        _DetailRow(
          'Descuento por caja',
          _benefitAmountLabel(display.discountPerBoxOverride!),
        ),
      ];
    }
    return _ruleRowsForPromotion(display.promotion);
  }

  List<_DetailRow> _ruleRowsForPromotion(Promotion promotion) {
    if (promotion is FixedDiscountPromotion) {
      return [
        _DetailRow('Minimo', _boxesLabel(promotion.minBoxes)),
        _DetailRow('Descuento', _benefitAmountLabel(promotion.benefit.amount)),
      ];
    }

    if (promotion is GiftPromotion) {
      return [
        _DetailRow('Minimo', _boxesLabel(promotion.minBoxes)),
        _DetailRow('Bonificacion', _giftLabel(promotion.benefit.pieces)),
      ];
    }

    if (promotion is TieredDiscountPromotion) {
      final tiers = [...promotion.tiers]
        ..sort((a, b) => a.minBoxes.compareTo(b.minBoxes));

      return tiers
          .map(
            (tier) => _DetailRow(
              _boxesLabel(tier.minBoxes),
              _benefitAmountLabel(tier.discountPerBox),
            ),
          )
          .toList();
    }

    if (promotion is ComboPromotion) {
      return promotion.requirements.map((req) {
        final products = req.productIds.map(_productName).join(', ');
        return _DetailRow(_boxesLabel(req.boxes), products);
      }).toList();
    }

    if (promotion is VolumePromotion) {
      return [
        _DetailRow('Minimo', _boxesLabel(promotion.minBoxes)),
        _DetailRow(
          'Utilidad',
          '+\$${promotion.incrementalProfit.toStringAsFixed(0)}',
        ),
      ];
    }

    return const [_DetailRow('Vigencia', 'Promoci\u00f3n activa')];
  }

  List<_DetailRow> _commercialRows(_PromotionDisplayModel display) {
    final promotion = display.promotion;
    final ids = _productIds(promotion);
    final firstProduct = ids.isEmpty ? null : _productData(ids.first);
    final boxPrice = _number(firstProduct?['precio_caja']);
    final publicBoxPrice = _number(firstProduct?['precio_reventa']);
    final pieces = _number(firstProduct?['piezas_caja'], fallback: 1);
    final unitPrice = pieces == 0 ? 0 : boxPrice / pieces;
    final publicUnitPrice = pieces == 0 ? 0 : publicBoxPrice / pieces;

    return [
      _DetailRow('Lista caja', '\$${boxPrice.toStringAsFixed(2)}'),
      _DetailRow('Lista pieza', '\$${unitPrice.toStringAsFixed(2)}'),
      _DetailRow('Publico caja', '\$${publicBoxPrice.toStringAsFixed(2)}'),
      _DetailRow('Publico pieza', '\$${publicUnitPrice.toStringAsFixed(2)}'),
      if (display.giftProduct != null)
        _DetailRow('Producto regalo', display.giftProduct!.commercialName),
      const _DetailRow('Vigencia', 'Promoci\u00f3n vigente'),
    ];
  }

  List<int> _productIds(Promotion promotion) {
    if (promotion is FixedDiscountPromotion) return promotion.productIds;
    if (promotion is TieredDiscountPromotion) return promotion.productIds;
    if (promotion is GiftPromotion) return promotion.productIds;
    if (promotion is VolumePromotion) return promotion.productIds;
    if (promotion is ComboPromotion) {
      return promotion.requirements
          .expand((requirement) => requirement.productIds)
          .toSet()
          .toList();
    }

    return [];
  }

  String _productName(int id) {
    final product = catalogResolver.resolve(id);
    if (product == null) return 'Producto promocional';

    return product.commercialName;
  }

  Map<String, dynamic>? _productData(int id) {
    return catalogResolver.resolve(id)?.data;
  }

  String _priceSummary(dynamic product) {
    if (product == null) return 'Sin precio';

    final boxPrice = _number(product['precio_caja']);
    final pieces = _number(product['piezas_caja'], fallback: 1);
    final unitPrice = pieces == 0 ? 0 : boxPrice / pieces;

    return 'Caja \$${boxPrice.toStringAsFixed(2)} / Pieza \$${unitPrice.toStringAsFixed(2)}';
  }

  String _benefitAmountLabel(double amount) {
    return '\$${amount.toStringAsFixed(0)} desc/caja';
  }

  String _giftLabel(double? pieces) {
    if (pieces == null || pieces <= 0) return 'Regalo';
    if (pieces == 1) return '1 bonificada';
    return '${_formatNumber(pieces)} bonificadas';
  }

  String? _giftBoxEquivalentLabel(double giftPieces, double piecesPerBox) {
    if (giftPieces <= 0 || piecesPerBox <= 0) return null;
    if (giftPieces != piecesPerBox) return null;

    return piecesPerBox == 1 ? 'Equivalente a 1 caja' : 'Equivalente a 1 caja';
  }

  String _boxesLabel(double boxes) {
    final formatted = _formatNumber(boxes);
    return boxes == 1 ? '1 caja' : '$formatted cajas';
  }

  String _formatNumber(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }

  double _number(Object? value, {double fallback = 0}) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }
}

class _PromotionDisplayModel {
  final Promotion promotion;
  final _PromotionMechanic mechanic;
  final String title;
  final String requirementLabel;
  final String benefitLabel;
  final List<_ResolvedProduct> products;
  final _ResolvedProduct? giftProduct;
  final double? boxesOverride;
  final double? discountPerBoxOverride;
  final String signature;

  const _PromotionDisplayModel({
    required this.promotion,
    required this.mechanic,
    required this.title,
    required this.requirementLabel,
    required this.benefitLabel,
    required this.products,
    required this.giftProduct,
    this.boxesOverride,
    this.discountPerBoxOverride,
    required this.signature,
  });
}

enum _PromotionMechanic {
  directDiscount,
  tieredDiscount,
  bonus,
  combo,
  gift,
  volumeProfit,
  unknown,
}

class _CatalogResolver {
  final Map<int, Map<String, dynamic>> productsById;
  final Map<int, List<Map<String, dynamic>>> productsByMasterId;
  final Map<String, List<Map<String, dynamic>>> productsByText;

  _CatalogResolver(List<dynamic> catalog)
    : productsById = {},
      productsByMasterId = {},
      productsByText = {} {
    for (final item in catalog) {
      if (item is! Map) continue;

      final product = Map<String, dynamic>.from(item);
      final productId = _intValue(product['id_producto'] ?? product['id']);
      final masterId = _intValue(product['id_maestro']);

      if (productId != null) productsById[productId] = product;
      if (masterId != null) {
        productsByMasterId.putIfAbsent(masterId, () => []).add(product);
      }

      for (final token in _textTokens(product)) {
        productsByText.putIfAbsent(token, () => []).add(product);
      }
    }
  }

  _CatalogResolver.empty()
    : productsById = {},
      productsByMasterId = {},
      productsByText = {};

  _ResolvedProduct? resolve(int id) {
    final direct = productsById[id];
    if (direct != null) return _ResolvedProduct(direct);

    final masterMatches = productsByMasterId[id];
    if (masterMatches != null && masterMatches.isNotEmpty) {
      return _ResolvedProduct(_representativeProduct(masterMatches));
    }

    final textMatches = productsByText[id.toString()];
    if (textMatches != null && textMatches.isNotEmpty) {
      return _ResolvedProduct(_representativeProduct(textMatches));
    }

    return null;
  }

  static Map<String, dynamic> _representativeProduct(
    List<Map<String, dynamic>> products,
  ) {
    return products.firstWhere(
      (product) => _textValue(product['imagen']).isNotEmpty,
      orElse: () => products.first,
    );
  }

  static List<String> _textTokens(Map<String, dynamic> product) {
    return [
          product['sku'],
          product['codigo'],
          product['clave'],
          product['familia'],
          product['nombre_familia'],
          product['nombre_maestro'],
          product['producto_maestro'],
          product['nombre_catalogo'],
        ]
        .map(_textValue)
        .where((value) => value.isNotEmpty)
        .map(_normalize)
        .toSet()
        .toList();
  }

  static int? _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static String _textValue(Object? value) => value?.toString().trim() ?? '';

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

class _ResolvedProduct {
  final Map<String, dynamic> data;

  const _ResolvedProduct(this.data);

  String get commercialName {
    final explicit = _firstText([
      data['nombre_maestro'],
      data['nombre_familia'],
      data['producto_maestro'],
      data['nombre_catalogo'],
      data['nombre'],
      data['name'],
    ]);

    if (explicit.isNotEmpty) return explicit;

    if (brand.isNotEmpty && presentation.isNotEmpty) {
      return ProductNameService.format(
        brand: brand,
        presentation: presentation,
      );
    }

    if (brand.isNotEmpty) return brand;
    if (family.isNotEmpty) return family;

    return 'Producto promocional';
  }

  String get brand => _firstText([data['marca'], data['brand']]);

  String get family => _firstText([
    data['nombre_familia'],
    data['familia'],
    data['categoria'],
    data['category'],
  ]);

  String get presentation =>
      _firstText([data['presentacion'], data['presentation'], data['formato']]);

  String get imageUrl => _firstText([
    data['imagen'],
    data['image'],
    data['image_url'],
    data['url_imagen'],
  ]);

  static String _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }

    return '';
  }
}

class _PromotionCard extends StatelessWidget {
  final Promotion promotion;
  final String productLabel;
  final String requirementLabel;
  final String benefitLabel;
  final VoidCallback onTap;

  const _PromotionCard({
    required this.promotion,
    required this.productLabel,
    required this.requirementLabel,
    required this.benefitLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE0E4DB)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFF9ECE0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_offer_outlined,
                  color: Color(0xFFCA7A2A),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF17231B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _PromoPill(label: requirementLabel),
                        _PromoPill(label: benefitLabel, highlighted: true),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Color(0xFF637062)),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromoPill extends StatelessWidget {
  final String label;
  final bool highlighted;

  const _PromoPill({required this.label, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: highlighted ? const Color(0xFF2D6A4F) : const Color(0xFFF1F3EE),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: highlighted ? Colors.white : const Color(0xFF17231B),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _BenefitHero extends StatelessWidget {
  final String benefitLabel;
  final String productLabel;
  final String description;

  const _BenefitHero({
    required this.benefitLabel,
    required this.productLabel,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF2D6A4F),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_offer_outlined,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  productLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            benefitLabel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w900,
              height: 1,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _OutcomePanel extends StatelessWidget {
  final _CommercialOutcome outcome;

  const _OutcomePanel({required this.outcome});

  @override
  Widget build(BuildContext context) {
    final normalBox = outcome.boxes <= 0 ? 0.0 : outcome.before / outcome.boxes;
    final promoBox = outcome.boxes <= 0 ? 0.0 : outcome.pays / outcome.boxes;
    final profitPerBox = outcome.boxes <= 0
        ? 0.0
        : outcome.totalGain / outcome.boxes;
    final profitPerPiece = outcome.saleUnit - outcome.finalUnit;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0E4DB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            outcome.summaryText,
            style: TextStyle(
              color: const Color(0xFF17231B),
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          _OutcomeLine(
            label: 'Normalmente la caja',
            value: '\$${normalBox.toStringAsFixed(2)}',
          ),
          _OutcomeLine(
            label: 'Con promocion la caja',
            value: '\$${promoBox.toStringAsFixed(2)}',
            emphasized: true,
          ),
          _OutcomeLine(
            label: 'Ganancia por caja',
            value: '\$${profitPerBox.toStringAsFixed(2)}',
          ),
          if (outcome.absorbedCost > 0)
            _OutcomeLine(
              label: 'Costo absorbido',
              value: '\$${outcome.absorbedCost.toStringAsFixed(2)}',
            ),
          _OutcomeLine(
            label: 'Cada pieza cuesta',
            value: '\$${outcome.finalUnit.toStringAsFixed(2)}',
          ),
          _OutcomeLine(
            label: 'Se vende por pieza',
            value: '\$${outcome.saleUnit.toStringAsFixed(2)}',
          ),
          _OutcomeLine(
            label: 'Utilidad por pieza',
            value: '\$${profitPerPiece.toStringAsFixed(2)}',
          ),
        ],
      ),
    );
  }
}

class _GiftOutcomePanel extends StatelessWidget {
  final _GiftOutcome outcome;

  const _GiftOutcomePanel({required this.outcome});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE0E4DB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mercancia extra para vender',
            style: TextStyle(
              color: Color(0xFF17231B),
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'En la compra de ${_GiftOutcome.formatNumber(outcome.requiredBoxes)} cajas recibes ${_GiftOutcome.formatNumber(outcome.giftPieces)} piezas adicionales de ${outcome.giftProductLabel} completamente gratis.',
            style: const TextStyle(
              color: Color(0xFF17231B),
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          _OutcomeLine(
            label: 'Bonificacion',
            value: '${_GiftOutcome.formatNumber(outcome.giftPieces)} piezas',
            emphasized: true,
          ),
          if (outcome.boxEquivalentLabel != null)
            _OutcomeLine(
              label: 'Equivalencia',
              value: outcome.boxEquivalentLabel!,
            ),
          _OutcomeLine(
            label: 'Valor comercial',
            value: '\$${outcome.commercialValue.toStringAsFixed(2)}',
          ),
          _OutcomeLine(
            label: 'Utilidad extra',
            value: '\$${outcome.potentialProfit.toStringAsFixed(2)}',
          ),
          _OutcomeLine(
            label: 'Compra requerida',
            value: '${_GiftOutcome.formatNumber(outcome.requiredBoxes)} cajas',
          ),
          _OutcomeLine(
            label: 'Producto regalo',
            value: outcome.giftProductLabel,
          ),
        ],
      ),
    );
  }
}

class _OutcomeLine extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;

  const _OutcomeLine({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: emphasized
                    ? const Color(0xFF17231B)
                    : const Color(0xFF637062),
                fontSize: emphasized ? 15 : 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: emphasized
                  ? const Color(0xFF2D6A4F)
                  : const Color(0xFF17231B),
              fontSize: emphasized ? 18 : 14,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactChips extends StatelessWidget {
  final List<String> chips;

  const _CompactChips({required this.chips});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: chips
          .map(
            (chip) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F3EE),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFE0E4DB)),
              ),
              child: Text(
                chip,
                style: const TextStyle(
                  color: Color(0xFF17231B),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _CommercialOutcome {
  final String summaryText;
  final String heroLabel;
  final double before;
  final double pays;
  final double saving;
  final double absorbedCost;
  final double finalUnit;
  final double saleUnit;
  final double totalGain;
  final double boxes;
  final double pieces;

  const _CommercialOutcome({
    required this.summaryText,
    required this.heroLabel,
    required this.before,
    required this.pays,
    required this.saving,
    required this.absorbedCost,
    required this.finalUnit,
    required this.saleUnit,
    required this.totalGain,
    required this.boxes,
    required this.pieces,
  });
}

class _GiftOutcome {
  final String heroLabel;
  final double giftPieces;
  final double commercialValue;
  final double potentialProfit;
  final double requiredBoxes;
  final String giftProductLabel;
  final String? boxEquivalentLabel;

  const _GiftOutcome({
    required this.heroLabel,
    required this.giftPieces,
    required this.commercialValue,
    required this.potentialProfit,
    required this.requiredBoxes,
    required this.giftProductLabel,
    required this.boxEquivalentLabel,
  });

  static String formatNumber(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }
}

class _DetailSection extends StatelessWidget {
  final String title;
  final List<_DetailRow> rows;

  const _DetailSection({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0E4DB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF17231B),
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          ...rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(
                      row.label,
                      style: const TextStyle(
                        color: Color(0xFF637062),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.value,
                      style: const TextStyle(
                        color: Color(0xFF17231B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow {
  final String label;
  final String value;

  const _DetailRow(this.label, this.value);
}
