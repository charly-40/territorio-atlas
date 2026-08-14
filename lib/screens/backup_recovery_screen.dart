import 'package:flutter/material.dart';

import '../controllers/history_controller.dart';
import '../utils/restart_widget.dart';

class BackupRecoveryScreen extends StatefulWidget {
  const BackupRecoveryScreen({super.key});

  @override
  State<BackupRecoveryScreen> createState() => _BackupRecoveryScreenState();
}

class _BackupRecoveryScreenState extends State<BackupRecoveryScreen> {
  final HistoryController _controller = HistoryController();

  @override
  void initState() {
    super.initState();
    _controller.onEvent = (message) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    };
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _restoreBackup() async {
    final restored = await _controller.handleRestoreFromFile(context);
    if (!mounted || !restored) return;

    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    RestartWidget.restartApp(context);
  }

  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required Color color,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F1),
      appBar: AppBar(
        title: const Text('Respaldos y Recuperacion'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: const Color(0xFF17231B),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Mantenimiento y continuidad operativa',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Color(0xFF17231B),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Estas acciones trabajan sobre la base completa de Atlas.',
            style: TextStyle(color: Color(0xFF566355), height: 1.4),
          ),
          const SizedBox(height: 18),
          _buildActionCard(
            icon: Icons.backup_outlined,
            title: 'Crear respaldo',
            subtitle:
                'Genera y valida una copia SQLite completa para guardar o compartir.',
            onTap: () => _controller.handleCreatePortableBackup(context),
            color: const Color(0xFF2D6A4F),
          ),
          const SizedBox(height: 12),
          _buildActionCard(
            icon: Icons.restore_outlined,
            title: 'Restaurar desde archivo',
            subtitle:
                'Selecciona un archivo .db, valida su integridad y recupera TA.',
            onTap: _restoreBackup,
            color: const Color(0xFFCA7A2A),
          ),
        ],
      ),
    );
  }
}
