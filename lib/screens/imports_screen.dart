import 'package:flutter/material.dart';

import '../controllers/dashboard_controller.dart';
import '../license/license_service.dart';

class ImportsScreen extends StatelessWidget {
  final DashboardController controller;

  final LicenseService licenseService;

  const ImportsScreen({
    super.key,
    required this.controller,
    required this.licenseService,
  });

  Widget _buildImportCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.blueGrey.shade50,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: Colors.blueGrey.shade900),
            ),

            const SizedBox(width: 18),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.black54, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFF3F8),

      appBar: AppBar(
        title: const Text('Importaciones'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.black87,
      ),

      body: Padding(
        padding: const EdgeInsets.all(18),

        child: ListView(
          children: [
            _buildImportCard(
              icon: Icons.upload_file_outlined,

              title: 'Importar ERP',

              subtitle: 'Clientes, rutas y datos operacionales.',

              onTap: () => controller.importERP(context),
            ),

            const SizedBox(height: 16),

            _buildImportCard(
              icon: Icons.analytics_outlined,

              title: 'Importar histórico comercial',

              subtitle: 'Reconstruye completamente el histórico de ventas.',

              onTap: () => controller.importSalesHistory(context),
            ),

            const SizedBox(height: 16),

            _buildImportCard(
              icon: Icons.update_outlined,

              title: 'Actualizar mes comercial',

              subtitle: 'Reemplaza únicamente el mes importado.',

              onTap: () => controller.importMonthlySales(context),
            ),
            const SizedBox(height: 16),

            _buildImportCard(
              icon: Icons.today_outlined,

              title: 'Importación diaria',

              subtitle: 'Importa intentos de compra operativos del ERP.',

              onTap: () => controller.importDailySales(context),
            ),
            const SizedBox(height: 16),

            _buildImportCard(
              icon: Icons.route_outlined,

              title: 'Importar recorridos',

              subtitle: 'Importa recorridos territoriales desde Google Earth.',

              onTap: () => controller.importRoutes(context),
            ),
          ],
        ),
      ),
    );
  }
}
