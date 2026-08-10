import 'dart:async';

import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/commercial_order.dart';
import '../models/editable_order.dart';
import '../models/promotions/combo_promotion.dart';
import '../models/promotions/fixed_discount_promotion.dart';
import '../models/promotions/gift_promotion.dart';
import '../models/promotions/promotion.dart';
import '../models/promotions/promotion_opportunity.dart';
import '../models/promotions/tiered_discount_promotion.dart';
import '../models/recommendation_item.dart';
import '../models/visit_context.dart';
import '../services/commercial_catalog_service.dart';
import '../services/commercial_reason_engine.dart';
import '../services/order_validation_engine.dart';
import '../services/promotions/promotion_opportunity_engine.dart';
import '../services/promotions/promotion_repository.dart';
import '../services/recommendation_service.dart';
import '../services/totals_engine.dart';

class AtlasSalesScreen extends StatefulWidget {
  final int customerId;
  final VisitContext contextData;

  const AtlasSalesScreen({
    super.key,
    required this.customerId,
    required this.contextData,
  });

  @override
  State<AtlasSalesScreen> createState() => _AtlasSalesScreenState();
}

class _AtlasSalesScreenState extends State<AtlasSalesScreen> {
  final _catalog = CommercialCatalogService.instance;
  final _recommendationService = RecommendationService();

  bool _loading = true;
  String _businessName = '';
  String _clientName = '';
  String _externalId = '';
  String? _appliedMessage;

  List<RecommendationItem> _suggestions = [];
  List<Promotion> _promotions = [];
  List<PromotionOpportunity> _opportunities = [];
  CommercialOrder? _order;
  _SalesFinancials _financials = _SalesFinancials.zero;

  final Map<int, double> _cartBoxes = {};
  final Set<String> _dismissedRecommendationKeys = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await _catalog.initialize();

      final db = await DatabaseHelper.instance.database;
      final customerRows = await db.rawQuery(
        '''
        SELECT
          external_id,
          business_name,
          client_name
        FROM clients
        WHERE id = ?
        ''',
        [widget.customerId],
      );

      if (customerRows.isEmpty) {
        if (!mounted) return;
        setState(() => _loading = false);
        return;
      }

      final customer = customerRows.first;
      _externalId = customer['external_id']?.toString() ?? '';
      _businessName = customer['business_name']?.toString() ?? '';
      _clientName = customer['client_name']?.toString() ?? '';

      final suggestions = await _recommendationService.getSuggestedOrder(
        _externalId,
      );
      final promotions = await PromotionRepository.loadPromotions();

      _cartBoxes
        ..clear()
        ..addEntries(
          suggestions
              .where((item) => item.suggestedBoxes > 0)
              .map((item) => MapEntry(item.productId, item.suggestedBoxes)),
        );

      _suggestions = suggestions;
      _promotions = promotions;
      _recalculate();

      if (!mounted) return;
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _recalculate() {
    final editableOrder = _editableOrderFromCart();
    final validation = OrderValidationEngine(
      commercialCatalog: _catalog,
    ).validate(editableOrder);
    final opportunities = PromotionOpportunityEngine.evaluate(
      catalog: _promotionCatalog(),
      cart: Map<int, double>.from(_cartBoxes),
      promotions: _promotions,
    );
    final baseOrder = CommercialOrder(
      customerId: _externalId,
      editableOrder: editableOrder,
      validation: validation,
      activePromotions: _promotions,
      promotionOpportunities: opportunities,
      input: CommercialOrderInput(estimatedNeeds: _estimatedNeeds()),
    );
    final order = TotalsEngine(commercialCatalog: _catalog).execute(baseOrder);

    CommercialReasonEngine(commercialCatalog: _catalog).generate(
      CommercialReasonEngineInput(order: order, activePromotions: _promotions),
    );

    _opportunities = opportunities;
    _order = order;
    _financials = _calculateFinancials(order);
  }

  EditableOrder _editableOrderFromCart() {
    final lines = <EditableOrderLine>[];

    for (final entry in _cartBoxes.entries) {
      if (entry.value <= 0) {
        continue;
      }

      final product = _catalog.getProduct(entry.key);
      final profile = _catalog.getCommercialProfile(entry.key);

      if (product == null || profile == null) {
        continue;
      }

      final piecesPerBox = product.piecesPerBox <= 0 ? 1 : product.piecesPerBox;
      final pieces = (entry.value * piecesPerBox).round();

      if (pieces <= 0) {
        continue;
      }

      lines.add(
        EditableOrderLine(
          productId: product.productId,
          productName: product.name,
          brand: product.brand,
          presentation: product.presentation,
          profileId: profile.key,
          quantityPieces: pieces,
          unitSalePieces: profile.unidadVentaPiezas,
          incrementPieces: profile.effectiveIncrementoPiezas,
          captureMode: profile.modoCaptura,
          fractionalSale: profile.ventaFraccionada,
          showFlavors: profile.mostrarSabores,
        ),
      );
    }

    lines.sort((a, b) {
      final left = _catalog.getCommercialOrder(a.productId) ?? a.productId;
      final right = _catalog.getCommercialOrder(b.productId) ?? b.productId;
      final orderCompare = left.compareTo(right);

      if (orderCompare != 0) {
        return orderCompare;
      }

      return a.productName.compareTo(b.productName);
    });

    return EditableOrder(
      lines: List<EditableOrderLine>.unmodifiable(lines),
      groups: List<EditableOrderGroup>.unmodifiable(_groupsFor(lines)),
    );
  }

  List<EditableOrderGroup> _groupsFor(List<EditableOrderLine> lines) {
    final grouped = <String, List<EditableOrderLine>>{};

    for (final line in lines) {
      grouped.putIfAbsent(line.profileId, () => []).add(line);
    }

    return grouped.entries.map((entry) {
      final first = entry.value.first;
      final profile = _catalog.getCommercialProfile(first.productId);

      return EditableOrderGroup(
        profileId: entry.key,
        captureMode: first.captureMode,
        allowAssortment: profile?.permiteSurtido ?? false,
        showFlavors: first.showFlavors,
        totalPieces: entry.value.fold<int>(
          0,
          (sum, line) => sum + line.quantityPieces,
        ),
        productIds: List<int>.unmodifiable(
          entry.value.map((line) => line.productId),
        ),
      );
    }).toList();
  }

  Map<int, Map<String, Object?>> _promotionCatalog() {
    return {
      for (final product in _catalog.products)
        product.productId: {
          'nombre': product.name,
          'marca': product.brand,
          'presentacion': product.presentation,
        },
    };
  }

  List<CommercialOrderNeedEstimate> _estimatedNeeds() {
    return _suggestions
        .map((item) {
          return CommercialOrderNeedEstimate(
            productId: item.productId,
            productName: item.productName,
            brand: '',
            presentation: '',
            suggestedQuantity: item.suggestedBoxes,
            confidence: item.recommendationType,
            frequency: item.frequency,
            averageBought: item.averageBoxes,
          );
        })
        .toList(growable: false);
  }

  _SalesFinancials _calculateFinancials(CommercialOrder order) {
    final editableOrder = order.editableOrder;

    if (editableOrder == null) {
      return _SalesFinancials.zero;
    }

    var publicSoldValue = 0.0;

    for (final line in editableOrder.lines) {
      final product = _catalog.getProduct(line.productId);

      if (product == null || product.piecesPerBox <= 0) {
        continue;
      }

      final publicPricePerPiece = product.publicPrice / product.piecesPerBox;
      publicSoldValue += publicPricePerPiece * line.quantityPieces;
    }

    final orderTotal = order.totals?.finalTotal ?? 0;
    final giftPublicValue = _giftPublicValue();
    final estimatedProfit = (publicSoldValue - orderTotal).clamp(
      0,
      double.infinity,
    );

    return _SalesFinancials(
      orderTotal: orderTotal,
      estimatedProfit: estimatedProfit.toDouble(),
      giftPublicValue: giftPublicValue,
      totalBenefit: estimatedProfit.toDouble() + giftPublicValue,
    );
  }

  double _giftPublicValue() {
    var value = 0.0;
    final promotionsById = {
      for (final promotion in _promotions) promotion.id: promotion,
    };

    for (final opportunity in _opportunities) {
      if (opportunity.missingProducts.isNotEmpty) {
        continue;
      }

      final promotion = promotionsById[opportunity.promotionId];
      final gift = _giftForPromotion(promotion);

      if (gift == null) {
        continue;
      }

      final product = _catalog.getProduct(gift.productId);

      if (product == null || product.piecesPerBox <= 0) {
        continue;
      }

      value += (product.publicPrice / product.piecesPerBox) * gift.pieces;
    }

    return value;
  }

  _GiftLine? _giftForPromotion(Promotion? promotion) {
    if (promotion is GiftPromotion) {
      final productId = promotion.benefit.productId;
      final pieces = promotion.benefit.pieces;

      if (productId != null && pieces != null && pieces > 0) {
        return _GiftLine(productId: productId, pieces: pieces);
      }
    }

    if (promotion is ComboPromotion) {
      final productId = promotion.benefit.productId;
      final pieces = promotion.benefit.pieces;

      if (productId != null && pieces != null && pieces > 0) {
        return _GiftLine(productId: productId, pieces: pieces);
      }
    }

    return null;
  }

  List<_GiftLine> _giftLines() {
    final result = <_GiftLine>[];
    final promotionsById = {
      for (final promotion in _promotions) promotion.id: promotion,
    };

    for (final opportunity in _opportunities) {
      if (opportunity.missingProducts.isNotEmpty) {
        continue;
      }

      final gift = _giftForPromotion(promotionsById[opportunity.promotionId]);

      if (gift != null) {
        result.add(gift);
      }
    }

    return result;
  }

  Map<int, double> _discountsByProductId() {
    final discounts = <int, double>{};
    final promotionsById = {
      for (final promotion in _promotions) promotion.id: promotion,
    };

    for (final opportunity in _opportunities) {
      if (opportunity.missingProducts.isNotEmpty) {
        continue;
      }

      final promotion = promotionsById[opportunity.promotionId];
      final productIds = _productIdsForPromotion(promotion);

      if (productIds.isEmpty || !_isDiscountPromotion(promotion)) {
        continue;
      }

      final productId = productIds.first;
      discounts[productId] =
          (discounts[productId] ?? 0) + opportunity.potentialBenefit;
    }

    return discounts;
  }

  List<int> _productIdsForPromotion(Promotion? promotion) {
    if (promotion is FixedDiscountPromotion) {
      return promotion.productIds;
    }

    if (promotion is TieredDiscountPromotion) {
      return promotion.productIds;
    }

    if (promotion is GiftPromotion) {
      return promotion.productIds;
    }

    if (promotion is ComboPromotion) {
      return promotion.requirements
          .expand((requirement) => requirement.productIds)
          .toList();
    }

    return const [];
  }

  bool _isDiscountPromotion(Promotion? promotion) {
    if (promotion is FixedDiscountPromotion ||
        promotion is TieredDiscountPromotion) {
      return true;
    }

    if (promotion is ComboPromotion) {
      return promotion.benefit.type.toLowerCase().contains('descuento');
    }

    return false;
  }

  List<_AtlasRecommendation> _recommendations() {
    final recommendations = <_AtlasRecommendation>[];

    for (final opportunity in _opportunities) {
      if (opportunity.missingProducts.isEmpty) {
        continue;
      }

      final firstMissing = opportunity.missingProducts.entries.first;
      final productName = _productName(firstMissing.key);
      final quantity = _formatQuantity(firstMissing.value);
      final unit = firstMissing.value == 1 ? 'caja' : 'cajas';
      final message =
          'Agrega $quantity $unit de $productName y gana '
          '\$${opportunity.potentialBenefit.toStringAsFixed(0)}.';

      recommendations.add(
        _AtlasRecommendation(
          key: 'promotion:${opportunity.promotionId}',
          message: message,
          additions: opportunity.missingProducts,
          priority: opportunity.potentialBenefit,
        ),
      );
    }

    final validation = _order?.validation;

    if (validation != null) {
      for (final issue in [...validation.errors, ...validation.suggestions]) {
        if (issue.productId == null ||
            issue.requiredQuantityPieces <= issue.currentQuantityPieces) {
          continue;
        }

        final missingPieces =
            issue.requiredQuantityPieces - issue.currentQuantityPieces;
        recommendations.add(
          _AtlasRecommendation(
            key: 'validation:${issue.productId}:${issue.violatedRule}',
            message:
                'Completa $missingPieces piezas para cerrar la captura de '
                '${_productName(issue.productId!)}.',
            additions: {
              issue.productId!: _boxesForPieces(
                issue.productId!,
                missingPieces,
              ),
            },
            priority: 25,
          ),
        );
      }
    }

    recommendations.removeWhere(
      (recommendation) =>
          _dismissedRecommendationKeys.contains(recommendation.key),
    );
    recommendations.sort((a, b) => b.priority.compareTo(a.priority));

    return recommendations;
  }

  double _boxesForPieces(int productId, int pieces) {
    final piecesPerBox = _catalog.getPiecesPerBox(productId);

    if (piecesPerBox == null || piecesPerBox <= 0) {
      return pieces.toDouble();
    }

    return pieces / piecesPerBox;
  }

  void _addRecommendation(_AtlasRecommendation recommendation) {
    setState(() {
      recommendation.additions.forEach((productId, boxes) {
        _cartBoxes[productId] = (_cartBoxes[productId] ?? 0) + boxes;
      });

      _dismissedRecommendationKeys.remove(recommendation.key);
      _appliedMessage = 'Aplicada';
      _recalculate();
    });

    Timer(const Duration(milliseconds: 650), () {
      if (!mounted) return;
      setState(() => _appliedMessage = null);
    });
  }

  void _dismissRecommendation(_AtlasRecommendation recommendation) {
    setState(() {
      _dismissedRecommendationKeys.add(recommendation.key);
    });
  }

  void _changeProduct(int productId, double deltaBoxes) {
    setState(() {
      final updated = (_cartBoxes[productId] ?? 0) + deltaBoxes;

      if (updated <= 0) {
        _cartBoxes.remove(productId);
      } else {
        _cartBoxes[productId] = updated;
      }

      _dismissedRecommendationKeys.clear();
      _recalculate();
    });
  }

  String _productName(int productId) {
    final product = _catalog.getProduct(productId);

    if (product != null && product.name.trim().isNotEmpty) {
      return product.name;
    }

    for (final suggestion in _suggestions) {
      if (suggestion.productId == productId) {
        return suggestion.productName;
      }
    }

    return 'Producto $productId';
  }

  String _quantityLabel(EditableOrderLine line) {
    final product = _catalog.getProduct(line.productId);
    final piecesPerBox = product?.piecesPerBox ?? line.unitSalePieces;

    if (piecesPerBox > 0 && line.quantityPieces % piecesPerBox == 0) {
      final boxes = line.quantityPieces / piecesPerBox;
      return '${_formatQuantity(boxes)} cj';
    }

    return '${line.quantityPieces} pz';
  }

  String _formatMoney(double value) {
    return '\$${value.toStringAsFixed(0)}';
  }

  String _formatQuantity(double value) {
    if (value == value.truncateToDouble()) {
      return value.toStringAsFixed(0);
    }

    return value.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final recommendations = _recommendations();
    final bestRecommendation = recommendations.isEmpty
        ? null
        : recommendations.first;
    final moreRecommendations = recommendations.length > 1;
    final lines = _order?.editableOrder?.lines ?? const <EditableOrderLine>[];
    final discounts = _discountsByProductId();
    final gifts = _giftLines();

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8F3),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  _AtlasSalesHeader(
                    businessName: _businessName,
                    clientName: _clientName,
                    financials: _financials,
                    formatMoney: _formatMoney,
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 16),
                      children: [
                        _RecommendationPanel(
                          recommendation: bestRecommendation,
                          hasMore: moreRecommendations,
                          appliedMessage: _appliedMessage,
                          onAdd: bestRecommendation == null
                              ? null
                              : () => _addRecommendation(bestRecommendation),
                          onDismiss: bestRecommendation == null
                              ? null
                              : () =>
                                    _dismissRecommendation(bestRecommendation),
                          onShowMore: moreRecommendations
                              ? () => _showMoreRecommendations(
                                  recommendations.skip(1).toList(),
                                )
                              : null,
                        ),
                        const SizedBox(height: 8),
                        const _SectionLabel('Pedido'),
                        const SizedBox(height: 4),
                        if (lines.isEmpty)
                          const _EmptyOrderMessage()
                        else
                          ...lines.map((line) {
                            return _OrderProductRow(
                              line: line,
                              quantityLabel: _quantityLabel(line),
                              subtotal: _lineSubtotal(line),
                              discount: discounts[line.productId] ?? 0,
                              validationMessage: _validationMessage(line),
                              formatMoney: _formatMoney,
                              onDecrease: () =>
                                  _changeProduct(line.productId, -0.25),
                              onIncrease: () =>
                                  _changeProduct(line.productId, 0.25),
                            );
                          }),
                        ...gifts.map(
                          (gift) => _GiftProductRow(
                            name: _productName(gift.productId),
                            pieces: gift.pieces,
                            value: _giftLineValue(gift),
                            formatMoney: _formatMoney,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  double _lineSubtotal(EditableOrderLine line) {
    final pricePerPiece = _catalog.getPricePerPiece(line.productId) ?? 0;
    return pricePerPiece * line.quantityPieces;
  }

  double _giftLineValue(_GiftLine gift) {
    final product = _catalog.getProduct(gift.productId);

    if (product == null || product.piecesPerBox <= 0) {
      return 0;
    }

    return (product.publicPrice / product.piecesPerBox) * gift.pieces;
  }

  String? _validationMessage(EditableOrderLine line) {
    final validation = _order?.validation;

    if (validation == null) {
      return null;
    }

    for (final issue in validation.errors) {
      if (issue.productId == line.productId &&
          issue.requiredQuantityPieces > issue.currentQuantityPieces) {
        final missing =
            issue.requiredQuantityPieces - issue.currentQuantityPieces;
        return 'Faltan $missing piezas para cerrar la caja';
      }
    }

    return null;
  }

  Future<void> _showMoreRecommendations(
    List<_AtlasRecommendation> recommendations,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        return SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemBuilder: (context, index) {
              final recommendation = recommendations[index];

              return ListTile(
                dense: true,
                title: Text(recommendation.message),
                trailing: TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _addRecommendation(recommendation);
                  },
                  child: const Text('Agregar'),
                ),
              );
            },
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemCount: recommendations.length,
          ),
        );
      },
    );
  }
}

class _AtlasSalesHeader extends StatelessWidget {
  final String businessName;
  final String clientName;
  final _SalesFinancials financials;
  final String Function(double) formatMoney;

  const _AtlasSalesHeader({
    required this.businessName,
    required this.clientName,
    required this.financials,
    required this.formatMoney,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 2,
      color: const Color(0xFF17231B),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              businessName.isEmpty ? 'Negocio' : businessName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w900,
              ),
            ),
            Text(
              clientName.isEmpty ? 'Cliente' : clientName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFDDE6DA),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  child: _HeaderMetric(
                    label: 'Pedido',
                    value: formatMoney(financials.orderTotal),
                  ),
                ),
                Expanded(
                  child: _HeaderMetric(
                    label: 'Utilidad',
                    value: formatMoney(financials.estimatedProfit),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: _HeaderMetric(
                    label: 'Obsequios',
                    value: formatMoney(financials.giftPublicValue),
                  ),
                ),
                Expanded(
                  child: _HeaderMetric(
                    label: 'Beneficio',
                    value: formatMoney(financials.totalBenefit),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  final String label;
  final String value;

  const _HeaderMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFFAFC3AD),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }
}

class _RecommendationPanel extends StatelessWidget {
  final _AtlasRecommendation? recommendation;
  final bool hasMore;
  final String? appliedMessage;
  final VoidCallback? onAdd;
  final VoidCallback? onDismiss;
  final VoidCallback? onShowMore;

  const _RecommendationPanel({
    required this.recommendation,
    required this.hasMore,
    required this.appliedMessage,
    required this.onAdd,
    required this.onDismiss,
    required this.onShowMore,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE0E4DB)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Atlas recomienda',
            style: TextStyle(
              color: Color(0xFF17231B),
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          if (appliedMessage != null)
            Text(
              appliedMessage!,
              style: const TextStyle(
                color: Color(0xFF2D6A4F),
                fontWeight: FontWeight.w900,
              ),
            )
          else if (recommendation == null)
            const Text(
              'Pedido listo.',
              style: TextStyle(fontWeight: FontWeight.w800),
            )
          else ...[
            Text(
              recommendation!.message,
              style: const TextStyle(
                color: Color(0xFF17231B),
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                FilledButton(
                  onPressed: onAdd,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    minimumSize: const Size(88, 34),
                  ),
                  child: const Text('Agregar'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onDismiss,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Ahora no'),
                ),
              ],
            ),
          ],
          if (hasMore && appliedMessage == null) ...[
            const SizedBox(height: 2),
            InkWell(
              onTap: onShowMore,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Ver mas recomendaciones...',
                  style: TextStyle(
                    color: Color(0xFF2D6A4F),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: Color(0xFF17231B),
        fontSize: 13,
        fontWeight: FontWeight.w900,
      ),
    );
  }
}

class _OrderProductRow extends StatelessWidget {
  final EditableOrderLine line;
  final String quantityLabel;
  final double subtotal;
  final double discount;
  final String? validationMessage;
  final String Function(double) formatMoney;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  const _OrderProductRow({
    required this.line,
    required this.quantityLabel,
    required this.subtotal,
    required this.discount,
    required this.validationMessage,
    required this.formatMoney,
    required this.onDecrease,
    required this.onIncrease,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 5,
                child: Text(
                  line.productName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF17231B),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              SizedBox(
                width: 54,
                child: Text(
                  quantityLabel,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              SizedBox(
                width: 58,
                child: Text(
                  formatMoney(subtotal),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _QuantityStepper(
                value: _compactQuantity(quantityLabel),
                onDecrease: onDecrease,
                onIncrease: onIncrease,
              ),
            ],
          ),
          if (discount > 0)
            _LineNote('-${formatMoney(discount)} descuento aplicado'),
          if (validationMessage != null) _LineNote(validationMessage!),
        ],
      ),
    );
  }

  static String _compactQuantity(String label) {
    return label.split(' ').first;
  }
}

class _GiftProductRow extends StatelessWidget {
  final String name;
  final double pieces;
  final double value;
  final String Function(double) formatMoney;

  const _GiftProductRow({
    required this.name,
    required this.pieces,
    required this.value,
    required this.formatMoney,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF17231B),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${_formatGiftPieces(pieces)} pz',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatMoney(value),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          _LineNote('${_formatGiftPieces(pieces)} piezas gratis'),
        ],
      ),
    );
  }

  static String _formatGiftPieces(double value) {
    if (value == value.truncateToDouble()) {
      return value.toStringAsFixed(0);
    }

    return value.toStringAsFixed(2);
  }
}

class _QuantityStepper extends StatelessWidget {
  final String value;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  const _QuantityStepper({
    required this.value,
    required this.onDecrease,
    required this.onIncrease,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(label: '-', onTap: onDecrease),
        SizedBox(
          width: 28,
          child: Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF17231B),
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        _StepButton(label: '+', onTap: onIncrease),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _StepButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        width: 24,
        height: 26,
        alignment: Alignment.center,
        child: Text(
          label,
          style: const TextStyle(
            color: Color(0xFF2D6A4F),
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _LineNote extends StatelessWidget {
  final String text;

  const _LineNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Color(0xFF2D6A4F),
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _EmptyOrderMessage extends StatelessWidget {
  const _EmptyOrderMessage();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Center(
        child: Text(
          'Sin pedido sugerido.',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _AtlasRecommendation {
  final String key;
  final String message;
  final Map<int, double> additions;
  final double priority;

  const _AtlasRecommendation({
    required this.key,
    required this.message,
    required this.additions,
    required this.priority,
  });
}

class _GiftLine {
  final int productId;
  final double pieces;

  const _GiftLine({required this.productId, required this.pieces});
}

class _SalesFinancials {
  final double orderTotal;
  final double estimatedProfit;
  final double giftPublicValue;
  final double totalBenefit;

  const _SalesFinancials({
    required this.orderTotal,
    required this.estimatedProfit,
    required this.giftPublicValue,
    required this.totalBenefit,
  });

  static const zero = _SalesFinancials(
    orderTotal: 0,
    estimatedProfit: 0,
    giftPublicValue: 0,
    totalBenefit: 0,
  );
}
