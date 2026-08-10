import 'package:flutter/material.dart';
import '../controllers/audit_controller.dart';
import '../controllers/audit_coordinator.dart';

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  late final AuditController _controller;
  late final AuditCoordinator _coordinator;

  @override
  void initState() {
    super.initState();
    _controller = AuditController();
    _coordinator = AuditCoordinator();
    _controller.loadClients();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openEditClient(int clientId) async {
    final changed = await _coordinator.openEditClient(context, clientId);
    if (changed == true) {
      await _controller.loadClients();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Scaffold(
          appBar: AppBar(title: const Text('Validación de Clientes')),
          body: _controller.loading
              ? const Center(child: CircularProgressIndicator())
              : _controller.clients.isEmpty
                  ? const Center(
                      child: Text(
                        '✅ Todo en orden',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _controller.clients.length,
                      itemBuilder: (context, index) {
                        final client = _controller.clients[index];
                        final color = _controller.issueColor(client);

                        return Card(
                          color: color.withValues(alpha: 0.15),
                          margin: const EdgeInsets.all(8),
                          child: ListTile(
                            leading: Icon(Icons.warning, color: color),
                            title: Text(client['business_name'] ?? 'Sin nombre'),
                            subtitle: Text(_controller.issues(client)),
                            trailing: const Icon(Icons.edit),
                            onTap: () => _openEditClient(client['id']),
                          ),
                        );
                      },
                    ),
        );
      },
    );
  }
}
