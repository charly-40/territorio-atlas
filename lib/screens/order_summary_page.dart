import 'dart:developer' as developer;

import 'package:flutter/material.dart';

import '../models/promotions/combo_promotion.dart';

import '../models/promotions/promotion.dart';

import '../models/recommendation_item.dart';

import '../services/promotions/promotion_repository.dart';

import '../models/promotions/promotion_opportunity.dart';

import '../services/commercial_cart.dart';

import '../services/product_catalog_order_service.dart';

import '../services/product_catalog_service.dart';

import '../services/promotions/promotion_opportunity_engine.dart';

class OrderSummaryPage extends StatefulWidget {
  final String customerName;

  final List<RecommendationItem> suggestions;

  final CommercialCart commercialCart;

  const OrderSummaryPage({
    super.key,

    required this.customerName,

    required this.suggestions,

    required this.commercialCart,
  });

  @override
  State<OrderSummaryPage> createState() => _OrderSummaryPageState();
}

class _OrderSummaryPageState extends State<OrderSummaryPage> {
  static const _logName = 'OrderSummaryPage';

  List<PromotionOpportunity> opportunities = [];

  List<Promotion> promotions = [];

  Map<int, dynamic> catalog = {};

  final Set<String> ignoredPromotionIds = {};

  bool loadingPromotions = true;

  @override
  void initState() {
    super.initState();

    loadPromotions();
  }

  Future<void> loadPromotions() async {
    try {
      _log(
        'loadPromotions start file=order_summary_page.dart '
        'cart contents=${widget.commercialCart.currentPA}',
      );

      final loadedPromotions = await PromotionRepository.loadPromotions();

      final comboPromotions = loadedPromotions
          .whereType<ComboPromotion>()
          .toList();

      _log(
        'after parse/load promotions file=order_summary_page.dart '
        'promotions.length=${loadedPromotions.length} '
        'combo promotions count=${comboPromotions.length} '
        'comboIds=${comboPromotions.map((promo) => promo.id).toList()}',
      );

      final loadedCatalog = await ProductCatalogService().loadCatalogMap();

      _log(
        'after catalog load file=order_summary_page.dart '
        'catalog keys count=${loadedCatalog.keys.length} '
        'contains6432=${loadedCatalog.containsKey(6432)} '
        'contains6832=${loadedCatalog.containsKey(6832)} '
        'contains6382=${loadedCatalog.containsKey(6382)}',
      );

      _log(
        'before evaluate file=order_summary_page.dart '
        'promotions.length=${loadedPromotions.length} '
        'combo promotions count=${comboPromotions.length} '
        'catalog keys count=${loadedCatalog.keys.length} '
        'cart contents=${widget.commercialCart.currentPA}',
      );

      final opportunityResults = _evaluateOpportunities(
        promotions: loadedPromotions,
        catalog: loadedCatalog,
      );

      _log(
        'after evaluate file=order_summary_page.dart '
        'generated opportunities count=${opportunityResults.length}',
      );

      for (final opportunity in opportunityResults) {
        _log(
          'opportunity result file=order_summary_page.dart '
          'id=${opportunity.promotionId} '
          'missing=${opportunity.missingProducts} '
          'benefit=${opportunity.potentialBenefit}',
        );
      }

      if (!mounted) return;

      setState(() {
        promotions = loadedPromotions;

        catalog = loadedCatalog;

        opportunities = opportunityResults;

        loadingPromotions = false;
      });

      _log(
        'after setState file=order_summary_page.dart '
        'opportunities.length=${opportunities.length} '
        'loadingPromotions=$loadingPromotions',
      );
    } catch (error, stackTrace) {
      _logError(
        'loadPromotions failed file=order_summary_page.dart',
        error,
        stackTrace,
      );

      if (!mounted) return;

      setState(() {
        opportunities = [];

        loadingPromotions = false;
      });

      _log(
        'after catch setState file=order_summary_page.dart '
        'opportunities.length=${opportunities.length} '
        'loadingPromotions=$loadingPromotions',
      );
    }
  }

  static void _log(String message) {
    developer.log(message, name: _logName);
  }

  static void _logError(String message, Object error, StackTrace stackTrace) {
    developer.log(
      message,
      name: _logName,
      error: error,
      stackTrace: stackTrace,
    );
  }

  List<PromotionOpportunity> _evaluateOpportunities({
    required List<Promotion> promotions,
    required Map<int, dynamic> catalog,
  }) {
    return PromotionOpportunityEngine.evaluate(
      cart: widget.commercialCart.currentPA,
      promotions: promotions,
      catalog: catalog,
    );
  }

  void _updateCart(VoidCallback update) {
    setState(() {
      update();

      opportunities = _evaluateOpportunities(
        promotions: promotions,
        catalog: catalog,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final visibleOpportunities = opportunities
        .where(
          (opportunity) =>
              !ignoredPromotionIds.contains(opportunity.promotionId),
        )
        .toList();

    final cartEntries =
        widget.commercialCart.currentPA.entries
            .where((entry) => entry.value > 0)
            .toList()
          ..sort(
            (a, b) => ProductCatalogOrderService.compareProductIds(
              a.key,
              b.key,
              catalog,
            ),
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Resumen pedido '
          '(${widget.customerName})',
        ),
      ),

      body: loadingPromotions
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (visibleOpportunities.isNotEmpty)
                  Card(
                    margin: const EdgeInsets.all(12),

                    child: Padding(
                      padding: const EdgeInsets.all(12),

                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          const Text(
                            'Oportunidades comerciales',

                            style: TextStyle(
                              fontWeight: FontWeight.bold,

                              fontSize: 18,
                            ),
                          ),

                          const SizedBox(height: 10),

                          ...visibleOpportunities.map((opportunity) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),

                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,

                                children: [
                                  Text(
                                    opportunity.description,

                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),

                                  const SizedBox(height: 4),

                                  Text(opportunity.commercialMessage),

                                  const SizedBox(height: 4),

                                  Text(
                                    'Beneficio potencial: '
                                    '\$${opportunity.potentialBenefit.toStringAsFixed(2)}',

                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),

                                  Row(
                                    children: [
                                      if (opportunity
                                          .missingProducts
                                          .isNotEmpty)
                                        TextButton.icon(
                                          icon: const Icon(Icons.check),
                                          label: const Text('Aceptar'),
                                          onPressed: () {
                                            _updateCart(() {
                                              for (final entry
                                                  in opportunity
                                                      .missingProducts
                                                      .entries) {
                                                widget.commercialCart
                                                    .addQuantity(
                                                      entry.key,
                                                      entry.value,
                                                    );
                                              }

                                              ignoredPromotionIds.add(
                                                opportunity.promotionId,
                                              );
                                            });
                                          },
                                        )
                                      else
                                        const Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Chip(
                                            avatar: Icon(Icons.check, size: 18),
                                            label: Text('Obtenida'),
                                          ),
                                        ),

                                      TextButton.icon(
                                        icon: const Icon(Icons.close),
                                        label: const Text('Ignorar'),
                                        onPressed: () {
                                          setState(() {
                                            ignoredPromotionIds.add(
                                              opportunity.promotionId,
                                            );
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),

                Expanded(
                  child: ListView.builder(
                    itemCount: cartEntries.length,

                    itemBuilder: (context, index) {
                      final entry = cartEntries[index];

                      return ListTile(
                        leading: const Icon(Icons.shopping_cart),

                        title: Text(_productName(entry.key)),

                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Restar',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () {
                                _updateCart(() {
                                  widget.commercialCart.removeQuantity(
                                    entry.key,
                                    0.25,
                                  );
                                });
                              },
                            ),
                            SizedBox(
                              width: 88,
                              child: Text(
                                '${_formatQuantity(entry.value)} cajas',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Sumar',
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () {
                                _updateCart(() {
                                  widget.commercialCart.addQuantity(
                                    entry.key,
                                    0.25,
                                  );
                                });
                              },
                            ),
                            IconButton(
                              tooltip: 'Eliminar',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () {
                                _updateCart(() {
                                  widget.commercialCart.removeQuantity(
                                    entry.key,
                                    entry.value,
                                  );
                                });
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      floatingActionButton: loadingPromotions
          ? null
          : FloatingActionButton(
              tooltip: 'Agregar producto',
              onPressed: _showAddProductDialog,
              child: const Icon(Icons.add),
            ),
    );
  }

  Future<void> _showAddProductDialog() async {
    final productController = TextEditingController();
    final quantityController = TextEditingController(text: '1');

    final result = await showDialog<({int productId, double quantity})>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Agregar producto'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: productController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'ID de producto'),
              ),
              TextField(
                controller: quantityController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Cajas'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final productId = int.tryParse(productController.text.trim());
                final quantity = double.tryParse(
                  quantityController.text.trim(),
                );

                if (productId == null || quantity == null || quantity <= 0) {
                  return;
                }

                Navigator.pop(context, (
                  productId: productId,
                  quantity: quantity,
                ));
              },
              child: const Text('Agregar'),
            ),
          ],
        );
      },
    );

    if (result == null || !mounted) {
      return;
    }

    _updateCart(() {
      widget.commercialCart.addQuantity(result.productId, result.quantity);
    });
  }

  String _productName(int productId) {
    RecommendationItem? suggestion;

    for (final item in widget.suggestions) {
      if (item.productId == productId) {
        suggestion = item;
        break;
      }
    }

    if (suggestion != null) {
      return suggestion.productName;
    }

    final product = catalog[productId];

    if (product is Map) {
      final name = product['nombre'] ?? product['name'];

      if (name != null && name.toString().trim().isNotEmpty) {
        return name.toString();
      }
    }

    return 'Producto $productId';
  }

  static String _formatQuantity(double quantity) {
    if (quantity == quantity.truncateToDouble()) {
      return quantity.toStringAsFixed(0);
    }

    return quantity.toStringAsFixed(2);
  }
}
