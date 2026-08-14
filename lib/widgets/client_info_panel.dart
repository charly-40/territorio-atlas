import 'package:flutter/material.dart';
import '../screens/atlas_sales_screen.dart';
import '../screens/edit_client_screen.dart';
import '../screens/insights_page.dart';
import '../models/visit_context.dart';
import '../screens/recommendations_page.dart';

class ClientInfoPanel extends StatelessWidget {
  final Map<String, dynamic>? client;
  final VoidCallback? onClientUpdated;

  final VisitContext contextData;

  const ClientInfoPanel({
    super.key,
    required this.client,
    this.onClientUpdated,
    required this.contextData,
  });

  @override
  Widget build(BuildContext context) {
    if (client == null) return const SizedBox.shrink();

    final observations = (client!['observations'] ?? '').toString();
    final phone = (client!['phone'] ?? '').toString().trim();

    return Positioned(
      left: 16,
      right: 16,
      bottom: 50,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () async {
          if (client!['id'] == null) return;

          final changed = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => EditClientScreen(clientId: client!['id']),
            ),
          );

          if (changed == true && onClientUpdated != null) {
            onClientUpdated!();
          }
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 🟢 NEGOCIO
              Text(
                client!['business_name'] ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 6),

              // 🟢 NOMBRE COMPLETO
              Text(
                '${client!['client_name'] ?? ''} '
                '${client!['last_name_p'] ?? ''} '
                '${client!['last_name_m'] ?? ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),

              const SizedBox(height: 8),

              // 🟢 RECURSOS
              Text(
                'Recursos: '
                '${client!['has_fridge'] == 1 ? "🧊 " : ""}'
                '${client!['has_display'] == 1 ? "🧾 " : ""}'
                '${client!['has_cooler'] == 1 ? "❄ " : ""}'
                '${client!['has_tables'] == 1 ? "🪑 " : ""}',
                style: const TextStyle(color: Colors.white),
              ),

              const SizedBox(height: 8),

              Text(
                'Teléfono: ${phone.isEmpty ? "Sin teléfono registrado" : phone}',
                style: const TextStyle(color: Colors.white70, fontSize: 14),
              ),

              // 🟢 OBSERVACIONES
              if (observations.isNotEmpty) ...[
                const SizedBox(height: 8),

                const Text(
                  "Observaciones:",
                  style: TextStyle(
                    color: Colors.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  observations,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.analytics),

                      label: const Text('Información'),

                      onPressed: () async {
                        final customerId = client!['id'] as int?;

                        if (customerId == null) {
                          return;
                        }

                        await Navigator.push(
                          context,

                          MaterialPageRoute(
                            builder: (_) => InsightsPage(
                              customerId: customerId,

                              context: contextData,
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(width: 10),

                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.shopping_cart),

                      label: const Text('Pedido'),

                      onPressed: () async {
                        await Navigator.push(
                          context,

                          MaterialPageRoute(
                            builder: (_) => RecommendationsPage(
                              customerId: client!['id'] as int,

                              contextData: contextData,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.storefront_outlined),
                  label: const Text('Atlas Sales (prueba)'),
                  onPressed: () async {
                    final customerId = client!['id'] as int?;

                    if (customerId == null) {
                      return;
                    }

                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AtlasSalesScreen(
                          customerId: customerId,
                          contextData: contextData,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
