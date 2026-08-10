import 'package:flutter/material.dart';

import '../controllers/offline_maps_controller.dart';
import '../services/operation_context_service.dart';

class OfflineMapsScreen extends StatefulWidget {
  const OfflineMapsScreen({super.key});

  @override
  State<OfflineMapsScreen> createState() => _OfflineMapsScreenState();
}

class _OfflineMapsScreenState extends State<OfflineMapsScreen> {
  final OfflineMapsController _controller = OfflineMapsController();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final route = OperationContextService.activeRoute;

        return Scaffold(
          appBar: AppBar(title: const Text('Mapas offline')),

          body: Padding(
            padding: const EdgeInsets.all(20),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),

                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),

                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),

                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      const Text(
                        'Operación activa',
                        style: TextStyle(fontSize: 13, color: Colors.black54),
                      ),

                      const SizedBox(height: 6),

                      Text(
                        'Ruta ${route ?? '-'}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                Tooltip(
                  message: 'Descargar mapa offline de la ruta activa',

                  child: SizedBox(
                    width: double.infinity,

                    height: 54,

                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.download),

                      label: const Text('Descargar mapa offline'),

                      onPressed: route == null
                          ? null
                          : () async {
                              await _controller.downloadRouteMap(route);
                            },
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                if (_controller.downloading)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      const Text('Descargando mapa...'),

                      const SizedBox(height: 12),

                      LinearProgressIndicator(
                        value: _controller.total == 0
                            ? null
                            : _controller.progress / _controller.total,
                      ),

                      const SizedBox(height: 12),

                      Text('${_controller.progress} / ${_controller.total}'),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
