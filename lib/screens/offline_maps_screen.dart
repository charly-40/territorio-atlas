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
  void initState() {
    super.initState();
    _controller.refreshOfflineTileCount();
  }

  Future<void> _confirmAndDeleteOfflineMaps() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Eliminar todos los mapas offline?'),
        content: const Text(
          'Se eliminarán los mapas descargados y almacenados en este '
          'dispositivo. Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar mapas'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;

    try {
      final result = await _controller.deleteOfflineMaps();
      if (!mounted || result == null) return;

      final message = result.failed == 0
          ? 'Se eliminaron ${result.deleted} mosaicos offline.'
          : 'Se eliminaron ${result.deleted} mosaicos; '
                '${result.failed} no se pudieron eliminar.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudieron eliminar los mapas: $error')),
      );
    }
  }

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

                      onPressed: route == null || _controller.busy
                          ? null
                          : () async {
                              await _controller.downloadRouteMap(route);
                            },
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.delete_forever),
                    label: const Text('Eliminar mapas offline'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade700),
                    ),
                    onPressed: _controller.busy
                        ? null
                        : _confirmAndDeleteOfflineMaps,
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  _controller.installedTileCount == null
                      ? 'Consultando mapas offline...'
                      : _controller.installedTileCount == 0
                      ? 'No hay mapas offline instalados.'
                      : 'Mosaicos offline instalados: '
                            '${_controller.installedTileCount}',
                ),

                if (_controller.busy)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text(
                        _controller.deleting
                            ? 'Eliminando mapas offline...'
                            : 'Descargando mapa...',
                      ),

                      const SizedBox(height: 12),

                      if (_controller.downloading)
                        LinearProgressIndicator(
                          value: _controller.total == 0
                              ? null
                              : _controller.progress / _controller.total,
                        )
                      else
                        const LinearProgressIndicator(),

                      const SizedBox(height: 12),

                      if (_controller.downloading)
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
