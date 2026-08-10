import 'package:flutter/material.dart';

import '../controllers/bitacora_coordinator.dart';
import '../services/operational_movement_service.dart';
import '../services/operation_context_service.dart';

class ErpSyncScreen extends StatefulWidget {
  const ErpSyncScreen({super.key});

  @override
  State<ErpSyncScreen> createState() => _ErpSyncScreenState();
}

class _ErpSyncScreenState extends State<ErpSyncScreen> {
  final OperationalMovementService _service = OperationalMovementService();
  final BitacoraCoordinator _coordinator = BitacoraCoordinator();

  bool loading = true;
  bool showingSent = false;
  OperationalMovementScope scope = OperationalMovementScope.daily;
  OperationalMovementReport? report;

  @override
  void initState() {
    super.initState();
    loadReport();
  }

  Future<void> loadReport() async {
    setState(() {
      loading = true;
    });

    final data = await _service.buildReport(scope: scope, sent: showingSent);

    if (!mounted) return;
    setState(() {
      report = data;
      loading = false;
    });
  }

  Future<void> exportPdf() async {
    final current = report;
    if (current == null) return;

    final file = await _service.exportPdf(current);
    await _coordinator.shareReport(file.path);

    if (!mounted || showingSent || current.clients.isEmpty) return;

    final markSent =
        await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Marcar instrucciones como enviadas'),
            content: const Text(
              'El PDF fue generado para compartir por WhatsApp. '
              'Deseas marcar estos movimientos como enviados?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('No'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Marcar enviados'),
              ),
            ],
          ),
        ) ??
        false;

    if (markSent) {
      await _service.markReportAsSent(current);
      await loadReport();
    }
  }

  Future<void> markCurrentReportAsSent() async {
    final current = report;
    if (current == null) return;
    await _service.markReportAsSent(current);
    await loadReport();
  }

  void updateScope(OperationalMovementScope selected) {
    if (scope == selected) return;
    scope = selected;
    loadReport();
  }

  void updateSentFilter(bool sent) {
    if (showingSent == sent) return;
    showingSent = sent;
    loadReport();
  }

  @override
  Widget build(BuildContext context) {
    final current = report;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Instrucciones CRS'),
            Text(
              'Ruta ${OperationContextService.activeRoute ?? '-'} - '
              'Frecuencia ${OperationContextService.activeFrequency ?? '-'}',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Generar PDF',
            onPressed: current == null ? null : exportPdf,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ElevatedButton.icon(
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Marcar pendientes como enviados'),
            onPressed:
                !showingSent && current != null && current.clients.isNotEmpty
                ? markCurrentReportAsSent
                : null,
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Pendientes'),
                      selected: !showingSent,
                      onSelected: (selected) {
                        if (selected) updateSentFilter(false);
                      },
                    ),
                    const SizedBox(width: 10),
                    ChoiceChip(
                      label: const Text('Enviados'),
                      selected: showingSent,
                      onSelected: (selected) {
                        if (selected) updateSentFilter(true);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Diario'),
                      selected: scope == OperationalMovementScope.daily,
                      onSelected: (selected) {
                        if (selected) {
                          updateScope(OperationalMovementScope.daily);
                        }
                      },
                    ),
                    ChoiceChip(
                      label: const Text('Semanal'),
                      selected: scope == OperationalMovementScope.weekly,
                      onSelected: (selected) {
                        if (selected) {
                          updateScope(OperationalMovementScope.weekly);
                        }
                      },
                    ),
                    ChoiceChip(
                      label: const Text('Mensual'),
                      selected: scope == OperationalMovementScope.monthly,
                      onSelected: (selected) {
                        if (selected) {
                          updateScope(OperationalMovementScope.monthly);
                        }
                      },
                    ),
                  ],
                ),
                if (current != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Periodo: ${current.periodLabel}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : current == null || current.clients.isEmpty
                ? Center(
                    child: Text(
                      showingSent
                          ? 'No hay instrucciones enviadas'
                          : 'No hay instrucciones pendientes',
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: current.clients.length,
                    itemBuilder: (context, index) {
                      final client = current.clients[index];
                      return _ClientMovementCard(client: client);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ClientMovementCard extends StatelessWidget {
  final OperationalClientMovement client;

  const _ClientMovementCard({required this.client});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CLIENTE ERP: ${client.externalId}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              client.businessName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            const Text(
              'MOVIMIENTOS DETECTADOS',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...client.changes.map(_buildChange),
          ],
        ),
      ),
    );
  }

  Widget _buildChange(OperationalFieldChange change) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            change.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          ...change.instructionLines.map(
            (line) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(line),
            ),
          ),
        ],
      ),
    );
  }
}
