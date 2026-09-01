import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../map/local_tile_provider.dart';
import '../controllers/map_screen_controller.dart';
import '../widgets/map_app_bar.dart';
import '../license/license_service.dart';
import '../widgets/client_marker_layer.dart';
import '../widgets/client_info_panel.dart';
import '../widgets/map_route_selector.dart';
import '../widgets/map_action_buttons.dart';
import '../widgets/map_move_mode_banner.dart';
import '../services/operation_context_service.dart';

class MapScreen extends StatefulWidget {
  final LicenseService licenseService;
  final bool followMode;
  final int? frequency;
  final int? route;

  // NUEVO
  final double? focusLat;
  final double? focusLng;
  final int? focusClientId;

  const MapScreen({
    super.key,
    required this.licenseService,
    this.followMode = false,
    this.frequency,
    this.route,
    this.focusLat,
    this.focusLng,
    this.focusClientId,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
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

    _startOperationalPipeline();

    if (widget.focusLat != null && widget.focusLng != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _mapController.move(LatLng(widget.focusLat!, widget.focusLng!), 18);
      });
    }
  }

  Future<void> _startOperationalPipeline() async {
    await _controller.initialize(
      followMode: widget.followMode,
      frequency: widget.frequency,
      route: widget.route,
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

  Future<int?> _selectFollowFrequency(BuildContext context) async {
    if (OperationContextService.activeFrequency != null) {
      return OperationContextService.activeFrequency;
    }

    return await showDialog<int>(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text('Seleccionar frecuencia'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(6, (index) {
              final frequency = index + 1;
              return ListTile(
                title: Text('Frecuencia $frequency'),
                onTap: () => Navigator.pop(context, frequency),
              );
            }),
          ),
        );
      },
    );
  }

  Future<void> _switchToFollowMode(BuildContext context) async {
    final frequency = await _selectFollowFrequency(context);
    if (!context.mounted || frequency == null) return;

    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MapScreen(
          licenseService: widget.licenseService,
          followMode: true,
          frequency: frequency,
          route:
              OperationContextService.activeRoute ?? _controller.selectedRoute,
        ),
      ),
    );
  }

  Future<void> _switchToEditMode(BuildContext context) async {
    if (!mounted) return;

    await Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MapScreen(
          licenseService: widget.licenseService,
          route: OperationContextService.activeRoute,
          frequency: OperationContextService.activeFrequency,
        ),
      ),
    );
  }

  Color _clientMarkerColor(int frequency) {
    return _controller.clientMarkerColor(frequency);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Scaffold(
          appBar: MapAppBar(
            licenseService: widget.licenseService,
            followMode: _controller.followMode,
            isTracking: _controller.isTracking,
            isPaused: _controller.isPaused,
            selectedGuideSessions: _controller.selectedGuideSessions,
            hasRoutes: _controller.hasRoutes,
            hasGuideSessions: _controller.hasGuideSessions,
            onRouteSelectionRequested: () =>
                _controller.requestRouteSelection(context),
            onGuideSessionsSelectionRequested: () =>
                _controller.requestGuideSessionsSelection(context),
            onSwitchModeRequested: () async {
              if (_controller.followMode) {
                await _switchToEditMode(context);
              } else {
                await _switchToFollowMode(context);
              }
            },
          ),

          floatingActionButton: MapActionButtons(
            followMode: _controller.followMode,
            isTracking: _controller.isTracking,
            isPaused: _controller.isPaused,
            onResetVisits: _controller.handleResetVisits,
            onStart: () async {
              await _controller.handleStart(context);
            },
            onPause: _controller.pauseTracking,
            onStop: () async {
              await _controller.handleStop(context, widget.followMode);
            },
          ),

          body: Stack(
            children: [
              if (_controller.availableRoutes.isNotEmpty)
                MapRouteSelector(
                  routes: _controller.availableRoutes,
                  selectedRoute: _controller.selectedRoute,
                  onRouteChanged: _controller.handleRouteChanged,
                ),

              Positioned(
                top: 14,
                left: 20,
                right: 20,
                child: Card(
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _controller.followMode
                                ? 'Modo seguimiento activo'
                                : 'Modo edición activo',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _controller.followMode
                              ? 'Usa el icono del AppBar para cambiar al modo edición.'
                              : 'Usa el icono del AppBar para comenzar seguimiento.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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

                  if (_controller.logic.followMode &&
                      _controller.logic.guidePolylines.isNotEmpty)
                    PolylineLayer(polylines: _controller.logic.guidePolylines),

                  if (!_controller.logic.followMode)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _controller.logic.routePoints,
                          color: Colors.red,
                          strokeWidth: 4,
                        ),
                      ],
                    ),

                  ClientMarkerLayer(
                    clients: _controller.clients,
                    followMode: _controller.followMode,
                    visitedToday: _controller.visitedToday,
                    visitedSession: _controller.visitedSession,
                    selectedClientId: _controller.selectedClient?['id'],
                    getColor: _clientMarkerColor,
                    onTap: (c) async {
                      await _controller.handleClientMarkerTap(context, c);
                    },
                    onDoubleTap: (c) async {
                      await _controller.handleClientDoubleTap(context, c);
                    },
                  ),

                  if (_controller.currentPosition != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _controller.logic.currentPosition!,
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

              if (_controller.viewState.downloadingMap)
                Positioned(
                  top: 90,
                  left: 20,
                  right: 20,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    color: Colors.black87,
                    child: Text(
                      'Descargando mapa: ${_controller.viewState.downloadProgress} / ${_controller.viewState.downloadTotal}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),

              if (_controller.followMode)
                ClientInfoPanel(
                  client: _controller.selectedClient,
                  contextData: _controller.logic.currentContext,
                  onClientUpdated: () async {
                    await _controller.handleClientUpdated();
                  },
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
