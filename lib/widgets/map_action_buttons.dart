import 'package:flutter/material.dart';

class MapActionButtons extends StatelessWidget {
  final bool followMode;
  final bool isTracking;
  final bool isPaused;
  final VoidCallback onResetVisits;
  final Future<void> Function() onStart;
  final VoidCallback onPause;
  final Future<void> Function() onStop;

  const MapActionButtons({
    super.key,
    required this.followMode,
    required this.isTracking,
    required this.isPaused,
    required this.onResetVisits,
    required this.onStart,
    required this.onPause,
    required this.onStop,
  });

  Widget _buildTooltipFab({
    required String message,
    required String heroTag,
    required Color backgroundColor,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: message,
      child: FloatingActionButton(
        heroTag: heroTag,
        backgroundColor: backgroundColor,
        onPressed: onPressed,
        child: Icon(icon),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (followMode) {
      return _buildTooltipFab(
        message: 'Detener ruta',
        heroTag: 'stopRoute',
        backgroundColor: Colors.red,
        icon: Icons.stop,
        onPressed: () async {
          await onStop();
        },
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _buildTooltipFab(
          message: 'Reiniciar visitas del dia',
          heroTag: 'resetVisits',
          backgroundColor: Colors.purple,
          icon: Icons.refresh,
          onPressed: onResetVisits,
        ),
        const SizedBox(height: 10),
        _buildTooltipFab(
          message: 'Iniciar recorrido',
          heroTag: 'start',
          backgroundColor: Colors.green,
          icon: Icons.play_arrow,
          onPressed: () async {
            await onStart();
          },
        ),
        const SizedBox(height: 10),
        _buildTooltipFab(
          message: 'Pausar recorrido',
          heroTag: 'pause',
          backgroundColor: Colors.orange,
          icon: Icons.pause,
          onPressed: onPause,
        ),
        const SizedBox(height: 10),
        _buildTooltipFab(
          message: 'Detener recorrido',
          heroTag: 'stop',
          backgroundColor: Colors.red,
          icon: Icons.stop,
          onPressed: onStop,
        ),
      ],
    );
  }
}
