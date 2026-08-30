import 'package:flutter/material.dart';

import 'catalog_screen.dart';
import 'commercial_engine_diagnostic_screen.dart';
import 'promotions_screen.dart';

class CommercialAccessScreen extends StatelessWidget {
  const CommercialAccessScreen({super.key});

  static const Color _background = Color(0xFFF7F8F3);
  static const Color _ink = Color(0xFF17231B);
  static const Color _muted = Color(0xFF637062);
  static const Color _green = Color(0xFF2D6A4F);
  static const Color _orange = Color(0xFFCA7A2A);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text('Comercial'),
        backgroundColor: Colors.transparent,
        foregroundColor: _ink,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              const Text(
                'Territorio Atlas',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _ink,
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'By Charly',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _muted,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              _CommercialButton(
                label: 'Cat\u00e1logo de productos',
                icon: Icons.inventory_2_outlined,
                color: _green,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CatalogScreen()),
                  );
                },
              ),
              const SizedBox(height: 16),
              _CommercialButton(
                label: 'Promociones vigentes',
                icon: Icons.local_offer_outlined,
                color: _orange,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PromotionsScreen()),
                  );
                },
              ),
              const SizedBox(height: 16),
              _CommercialButton(
                label: 'Diagnostico BD FROID',
                icon: Icons.storage_outlined,
                color: _muted,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CommercialEngineDiagnosticScreen(),
                    ),
                  );
                },
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommercialButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _CommercialButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          height: 92,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const Icon(Icons.arrow_forward, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
