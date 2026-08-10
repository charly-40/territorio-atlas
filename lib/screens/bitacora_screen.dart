import 'package:flutter/material.dart';
import '../controllers/bitacora_controller.dart';
import '../controllers/bitacora_coordinator.dart';
import '../export/bitacora_exporter.dart';

class BitacoraScreen extends StatefulWidget {
  const BitacoraScreen({super.key});

  @override
  State<BitacoraScreen> createState() => _BitacoraScreenState();
}

class _BitacoraScreenState extends State<BitacoraScreen> {
  late final BitacoraController _controller;
  late final BitacoraCoordinator _coordinator;

  @override
  void initState() {
    super.initState();
    _controller = BitacoraController();
    _coordinator = BitacoraCoordinator();
    _controller.loadChanges();
  }

  Widget _buildScopeSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('Diario'),
            selected: _controller.selectedScope == BitacoraScope.daily,
            onSelected: (selected) {
              if (selected) {
                _controller.loadChanges(BitacoraScope.daily);
              }
            },
          ),
          const SizedBox(width: 10),
          ChoiceChip(
            label: const Text('Semanal'),
            selected: _controller.selectedScope == BitacoraScope.weekly,
            onSelected: (selected) {
              if (selected) {
                _controller.loadChanges(BitacoraScope.weekly);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStatsPanel() {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.blueGrey.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _statItem('Nuevos', _controller.stats['created']!, Colors.green),
          _statItem('Movidos', _controller.stats['moved']!, Colors.orange),
          _statItem('Editados', _controller.stats['edited']!, Colors.blue),
          _statItem('Eliminados', _controller.stats['deleted']!, Colors.red),
        ],
      ),
    );
  }

  Widget _statItem(String label, int value, Color color) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        if (_controller.loading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final clientes = _controller.clientes;

        return Scaffold(
          appBar: AppBar(
            title: Text(_controller.title),
            actions: [
              IconButton(
                icon: const Icon(Icons.share),
                onPressed: () async {
                  final text = await _controller.buildShareText();

                  final file = await BitacoraExporter.saveTextReport(text);

                  await _coordinator.shareReport(file.path);
                },
              ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildScopeSelector(),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Text(
                  _controller.subtitle,
                  style: const TextStyle(fontSize: 16, color: Colors.black54),
                ),
              ),
              _buildStatsPanel(),
              Expanded(
                child: clientes.isEmpty
                    ? Center(
                        child: Text(
                          _controller.selectedScope == BitacoraScope.weekly
                              ? 'No hay cambios registrados esta semana'
                              : 'No hay cambios registrados hoy',
                        ),
                      )
                    : ListView.builder(
                        itemCount: clientes.length,
                        itemBuilder: (context, index) {
                          final c = clientes[index];

                          return Card(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: ExpansionTile(
                              leading: const Icon(Icons.store),
                              title: Text(
                                '${c['external_id']} - ${c['business_name']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              children: [_buildCambios(c['changes'])],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCambios(List<Map<String, dynamic>> cambios) {
    return Column(
      children: cambios.map((change) {
        final label = change['label']?.toString() ?? 'Cambio';
        final before = change['before']?.toString() ?? '';
        final after = change['after']?.toString() ?? '';
        final subtitle = before.isEmpty && after.isEmpty
            ? ''
            : before.isEmpty
            ? after
            : after.isEmpty
            ? before
            : '$before → $after';

        return ListTile(
          title: Text(label),
          subtitle: subtitle.isNotEmpty ? Text(subtitle) : null,
        );
      }).toList(),
    );
  }
}
