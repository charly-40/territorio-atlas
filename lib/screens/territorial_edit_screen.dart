import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../controllers/map_screen_controller.dart';
import '../license/license_service.dart';
import '../map/local_tile_provider.dart';
import '../widgets/client_marker_layer.dart';
import '../widgets/map_move_mode_banner.dart';

class TerritorialEditScreen extends StatefulWidget {
  final LicenseService licenseService;
  final double? focusLat;
  final double? focusLng;
  final int? focusClientId;

  const TerritorialEditScreen({
    super.key,
    required this.licenseService,
    this.focusLat,
    this.focusLng,
    this.focusClientId,
  });

  @override
  State<TerritorialEditScreen> createState() => _TerritorialEditScreenState();
}

class _TerritorialEditScreenState extends State<TerritorialEditScreen> {
  final MapController _mapController = MapController();
  late final MapScreenController _controller;

  @override
  void initState() {
    super.initState();

    _controller = MapScreenController(mapController: _mapController)
      ..onEvent = (message) {
        if (!mounted) return;

        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      };

    _startTerritorialPipeline();

    if (widget.focusLat != null && widget.focusLng != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mapController.move(LatLng(widget.focusLat!, widget.focusLng!), 18);
      });
    }
  }

  Future<void> _startTerritorialPipeline() async {
    await _controller.initialize(
      followMode: false,
      focusClientId: widget.focusClientId,
    );

    if (!mounted) return;
    await _controller.loadSessions();
    if (!mounted) return;
    if (widget.focusLat == null || widget.focusLng == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.centerOnLoadedClientsIfNoGps();
      });
    }
    await _controller.initLocation();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _clientMarkerColor(int frequency) {
    return _controller.clientMarkerColor(frequency);
  }

  Future<void> _handleStartRoute() async {
    await _controller.handleStart(context);
  }

  Future<void> _handleStopRoute() async {
    await _controller.handleStop(context, false);
  }

  Widget _buildRecordingControls() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        FloatingActionButton(
          heroTag: 'territorialStart',
          backgroundColor: Colors.green,
          tooltip: 'Grabar recorrido',
          onPressed: _handleStartRoute,
          child: const Icon(Icons.play_arrow),
        ),
        const SizedBox(height: 10),
        FloatingActionButton(
          heroTag: 'territorialPause',
          backgroundColor: Colors.orange,
          tooltip: 'Pausar recorrido',
          onPressed: _controller.pauseTracking,
          child: const Icon(Icons.pause),
        ),
        const SizedBox(height: 10),
        FloatingActionButton(
          heroTag: 'territorialStop',
          backgroundColor: Colors.red,
          tooltip: 'Detener recorrido',
          onPressed: _handleStopRoute,
          child: const Icon(Icons.stop),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Edicion territorial'),
                Text(
                  _controller.isTracking
                      ? (_controller.isPaused
                            ? 'Recorrido pausado'
                            : 'Grabando recorrido')
                      : 'Construccion y correccion',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.route),
                tooltip: 'Cargar recorridos guia',
                onPressed: _controller.hasGuideSessions
                    ? () => _controller.requestGuideSessionsSelection(context)
                    : null,
              ),
            ],
          ),
          floatingActionButton: _buildRecordingControls(),
          body: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: const LatLng(19.4326, -99.1332),
                  initialZoom: 15,
                  onTap: (tapPos, point) async {
                    await _controller.handleMapTap(context, point);
                  },
                ),
                children: [
                  TileLayer(
                    tileProvider: LocalTileProvider(),
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.example.tracker_osm',
                  ),
                  if (_controller.guidePolylines.isNotEmpty)
                    PolylineLayer(polylines: _controller.guidePolylines),
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _controller.routePoints,
                        color: Colors.red,
                        strokeWidth: 4,
                      ),
                    ],
                  ),
                  ClientMarkerLayer(
                    clients: _controller.clients,
                    followMode: false,
                    visitedToday: _controller.visitedToday,
                    visitedSession: _controller.visitedSession,
                    selectedClientId: _controller.selectedClient?['id'],
                    getColor: _clientMarkerColor,
                    onTap: (client) async {
                      await _controller.handleClientMarkerTap(context, client);
                    },
                  ),
                  if (_controller.currentPosition != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _controller.currentPosition!,
                          width: 40,
                          height: 40,
                          child: const Icon(
                            Icons.my_location,
                            color: Colors.blue,
                            size: 30,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              if (_controller.moveClientMode)
                MapMoveModeBanner(onCancel: _controller.stopMoveClient),
            ],
          ),
        );
      },
    );
  }
}
