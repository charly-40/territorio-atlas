import 'package:flutter/material.dart';

import '../db/database_helper.dart';
import '../models/recommendation_item.dart';
import '../models/visit_context.dart';
import '../services/commercial_cart.dart';
import '../services/recommendation_service.dart';
import 'order_summary_page.dart';

class RecommendationsPage extends StatefulWidget {
  final int customerId;

  final VisitContext contextData;

  const RecommendationsPage({
    super.key,
    required this.customerId,
    required this.contextData,
  });

  @override
  State<RecommendationsPage> createState() => _RecommendationsPageState();
}

class _RecommendationsPageState extends State<RecommendationsPage> {
  final recommendationService = RecommendationService();

  bool loading = true;

  List<RecommendationItem> suggestions = [];

  late CommercialCart commercialCart;

  String customerName = '';

  @override
  void initState() {
    super.initState();

    loadSuggestions();
  }

  Future<void> loadSuggestions() async {
    final db = await DatabaseHelper.instance.database;

    final result = await db.rawQuery(
      '''
      SELECT
        external_id,
        business_name

      FROM clients

      WHERE id = ?
      ''',
      [widget.customerId],
    );

    if (result.isEmpty) {
      return;
    }

    final externalId = result.first['external_id'].toString();

    customerName = result.first['business_name']?.toString() ?? '';

    final data = await recommendationService.getSuggestedOrder(externalId);

    if (!mounted) return;

    final initialCart = <int, double>{};

    for (final item in data) {
      initialCart[item.productId] = item.suggestedBoxes;
    }

    commercialCart = CommercialCart(originalPS: initialCart);

    setState(() {
      suggestions = data;

      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Pedido sugerido '
          '($customerName)',
        ),
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : suggestions.isEmpty
          ? const Center(child: Text('No hay sugerencias'))
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: Text(
                          'PEDIDO SUGERIDO POR ATLAS',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      if (suggestions.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text('No hay pedido sugerido actual'),
                          ),
                        )
                      else
                        ...suggestions.map(
                          (item) => _SuggestedOrderCard(
                            item: item,
                            commercialCart: commercialCart,
                            onChanged: () => setState(() {}),
                          ),
                        ),
                    ],
                  ),
                ),

                if (suggestions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),

                    child: SizedBox(
                      width: double.infinity,

                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.edit_note),

                        label: const Text('Abrir pedido editable'),

                        onPressed: () {
                          Navigator.push(
                            context,

                            MaterialPageRoute(
                              builder: (_) => OrderSummaryPage(
                                customerName: customerName,

                                suggestions: suggestions,
                                commercialCart: commercialCart,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SuggestedOrderCard extends StatelessWidget {
  final RecommendationItem item;

  final CommercialCart commercialCart;

  final VoidCallback onChanged;

  const _SuggestedOrderCard({
    required this.item,
    required this.commercialCart,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),

      child: Padding(
        padding: const EdgeInsets.all(12),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            Row(
              children: [
                const Icon(Icons.shopping_cart, color: Colors.blue),

                const SizedBox(width: 12),

                Expanded(
                  child: Text(
                    item.productName,

                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),

                IconButton(
                  tooltip: 'Eliminar',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    final current = commercialCart.getQuantity(item.productId);

                    commercialCart.removeQuantity(item.productId, current);
                    onChanged();
                  },
                ),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                IconButton(
                  tooltip: 'Restar',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    commercialCart.removeQuantity(item.productId, 0.25);
                    onChanged();
                  },
                ),

                SizedBox(
                  width: 92,
                  child: Text(
                    '${_formatQuantity(commercialCart.getQuantity(item.productId))} cajas',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),

                IconButton(
                  tooltip: 'Sumar',
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () {
                    commercialCart.addQuantity(item.productId, 0.25);
                    onChanged();
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatQuantity(double quantity) {
    if (quantity == quantity.truncateToDouble()) {
      return quantity.toStringAsFixed(0);
    }

    return quantity.toStringAsFixed(2);
  }
}
