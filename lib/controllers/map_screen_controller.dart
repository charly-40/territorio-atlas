import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'map_controller.dart';
import 'map_screen_coordinator.dart';
import 'map_screen_interactor.dart';
import 'map_screen_view_state.dart';

class MapScreenController extends ChangeNotifier {
  final MapController mapController;
  final MapControllerLogic logic;
  final MapScreenInteractor interactor;
  final MapScreenCoordinator coordinator;
  final MapScreenViewState viewState;

  StreamSubscription<Position>? _positionSubscription;
  int? _focusClientId;
  bool _focusedClientSelected = false;

  void Function(String message)? onEvent;

  MapScreenController._({
    required this.mapController,
    required this.logic,
    required this.interactor,
    required this.coordinator,
    required this.viewState,
  }) {
    logic.onEvent = (message) => onEvent?.call(message);
    logic.addListener(_onLogicChanged);
    viewState.addListener(notifyListeners);
  }

  factory MapScreenController({
    required MapController mapController,
    MapControllerLogic? logic,
    MapScreenCoordinator? coordinator,
    MapScreenViewState? viewState,
  }) {
    final logicInstance = logic ?? MapControllerLogic();
    return MapScreenController._(
      mapController: mapController,
      logic: logicInstance,
      interactor: MapScreenInteractor(logicInstance),
      coordinator: coordinator ?? MapScreenCoordinator(),
      viewState: viewState ?? MapScreenViewState(),
    );
  }

  Future<void> initialize({
    required bool followMode,
    int? frequency,
    int? route,
    int? focusClientId,
  }) async {
    _focusClientId = focusClientId;

    if (focusClientId != null && !followMode) {
      viewState.startMoveClient(focusClientId);
    }

    await logic.initialize(
      follow: followMode,
      frequency: frequency,
      route: route,
    );
  }

  Future<void> initLocation() async {
    await Geolocator.requestPermission();

    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 2,
          ),
        ).listen((pos) async {
          final newPos = LatLng(pos.latitude, pos.longitude);
          await logic.onLocationUpdate(newPos);

          if (_focusClientId == null) {
            mapController.move(newPos, mapController.camera.zoom);
          }
        });
  }

  bool centerOnLoadedClientsIfNoGps() {
    if (logic.currentPosition != null || _focusClientId != null) return false;

    final points = _validClientPoints();
    if (points.isEmpty) return false;

    if (points.length == 1) {
      mapController.move(points.first, 16);
      return true;
    }

    mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.all(48),
        maxZoom: 16,
      ),
    );
    return true;
  }

  List<LatLng> _validClientPoints() {
    final points = <LatLng>[];

    for (final client in logic.clients) {
      final lat = _asDouble(client['lat']);
      final lng = _asDouble(client['lng']);
      if (!_isValidCoordinate(lat, lng)) continue;

      points.add(LatLng(lat!, lng!));
    }

    return points;
  }

  double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  bool _isValidCoordinate(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat == 0 && lng == 0) return false;
    return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
  }

  Future<void> loadSessions() async {
    final sessions = await interactor.getSessions();
    viewState.setAvailableSessions(sessions);
  }

  Future<void> requestRouteSelection(BuildContext context) async {
    final selected = await coordinator.chooseRouteSelection(
      context,
      viewState.availableRoutes,
      _buildRouteCounts(),
    );

    if (selected == null) return;

    viewState.setSelectedRoute(selected);
    await interactor.selectRoute(selected);
  }

  Future<void> requestGuideSessionsSelection(BuildContext context) async {
    final selected = await coordinator.chooseGuideSessions(
      context,
      viewState.availableSessions,
      logic.selectedGuideSessions,
    );

    if (selected == null) return;

    await interactor.loadGuideSessions(selected);
  }

  Future<bool> handleAddClientTap(BuildContext context, LatLng point) async {
    final result = await coordinator.navigateToAddClient(context, point);
    if (result == true) {
      await interactor.loadClients();
    }
    return result == true;
  }

  Future<void> handleClientMarkerTap(
    BuildContext context,
    Map<String, dynamic> client,
  ) async {
    logic.selectedClient = client;

    if (logic.followMode) {
      await interactor.manualVisit(client);
      return;
    }

    final option = await coordinator.chooseClientAction(context);
    if (!context.mounted) return;
    if (option == 'edit') {
      final changed = await coordinator.navigateToEditClient(
        context,
        client['id'] as int,
      );
      if (changed == true) {
        await interactor.loadClients();
      }
    } else if (option == 'move') {
      viewState.startMoveClient(client['id'] as int);
    }
  }

  Future<void> handleClientUpdated() async {
    final selectedId = logic.selectedClient?['id'];
    await interactor.loadClients();

    if (selectedId != null) {
      final updated = logic.clients
          .where((c) => c['id'] == selectedId)
          .toList();
      if (updated.isNotEmpty) {
        logic.selectedClient = updated.first;
      }
    }

    notifyListeners();
  }

  Color clientMarkerColor(int frequency) {
    switch (frequency) {
      case 1:
        return Colors.black;
      case 2:
        return Colors.green;
      case 3:
        return Colors.orange;
      case 4:
        return Colors.blue;
      case 5:
        return Colors.yellow.shade700;
      case 6:
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  Map<int, int> _buildRouteCounts() {
    final counts = <int, int>{};

    for (final client in logic.clients) {
      final route = client['route'] as int;
      counts[route] = (counts[route] ?? 0) + 1;
    }

    return counts;
  }

  Future<void> handleRouteChanged(int value) async {
    viewState.setSelectedRoute(value);
    await interactor.selectRoute(value);
  }

  Future<void> loadRoutesIfNeeded() async {
    if (_shouldBootstrapRoutes()) {
      await _loadRoutes();
    }
  }

  Future<void> _loadRoutes() async {
    if (!_shouldBootstrapRoutes()) return;

    final routes = logic.clients.map((c) => c['route'] as int).toSet().toList()
      ..sort();

    if (routes.isEmpty) return;

    viewState.setAvailableRoutes(routes);
    logic.activeRoute = viewState.selectedRoute;
    await logic.loadClients();
  }

  Future<void> handleResetVisits() async {
    await resetDailyVisits();
  }

  Future<void> resetDailyVisits() async {
    await interactor.resetDailyVisits();
    onEvent?.call('Visitas reiniciadas');
  }

  bool get followMode => logic.followMode;
  bool get isTracking => logic.isTracking;
  bool get isPaused => logic.isPaused;
  List<int> get selectedGuideSessions => logic.selectedGuideSessions;
  bool get hasRoutes => viewState.hasRoutes;
  bool get hasGuideSessions => viewState.hasGuideSessions;
  List<int> get availableRoutes => viewState.availableRoutes;
  int? get selectedRoute => viewState.selectedRoute;
  bool get moveClientMode => viewState.moveClientMode;
  Map<String, dynamic>? get selectedClient => logic.selectedClient;
  List<Map<String, dynamic>> get clients => logic.clients;
  List<int> get visitedToday => logic.visitedToday;
  List<int> get visitedSession => logic.visitedSession;
  LatLng? get currentPosition => logic.currentPosition;
  List<Polyline> get guidePolylines => logic.guidePolylines;
  List<LatLng> get routePoints => logic.routePoints;

  Future<void> handleClientDoubleTap(
    BuildContext context,
    Map<String, dynamic> client,
  ) async {
    if (!logic.followMode) return;

    viewState.startMoveClient(client['id'] as int);
    onEvent?.call('Toca el nuevo lugar para mover el cliente');
  }

  void stopMoveClient() {
    viewState.stopMoveClient();
  }

  Future<void> handleStart(BuildContext context) async {
    if (logic.isTracking && logic.isPaused) {
      resumeTracking();
      return;
    }

    if (logic.isTracking) return;

    final name = await requestSessionName(context);
    if (name == null || name.isEmpty) return;

    await startSession(name);
  }

  Future<String?> requestSessionName(BuildContext context) async {
    return await coordinator.requestSessionName(context);
  }

  Future<void> startSession(String name) async {
    await interactor.startSession(name);
  }

  void resumeTracking() {
    interactor.resumeTracking();
  }

  void pauseTracking() {
    interactor.pauseTracking();
  }

  Future<void> handleStop(BuildContext context, bool followMode) async {
    if (followMode) {
      final completed = await logic.isRouteCompleted();
      if (!completed) {
        if (!context.mounted) return;
        final closeIncomplete = await confirmIncompleteRoute(context);
        if (!closeIncomplete) {
          onEvent?.call('Ruta activa');
          return;
        }
      }

      final brokeOrder = await logic.didBreakRouteOrder();
      final sessionId = logic.currentSessionId;
      final route = logic.activeRoute;
      final frequency = logic.activeFrequency;
      var confirm = false;

      if (brokeOrder) {
        if (!context.mounted) return;
        confirm = await confirmBrokenOrder(context);
      }

      await stopSession();

      if (confirm) {
        if (sessionId != null && route != null && frequency != null) {
          await updateRouteOrderFromVisitedSession(sessionId, route, frequency);
          onEvent?.call('Ruta actualizada con el orden real');
        }
      }

      return;
    }

    await stopSession();
  }

  Future<bool> confirmMoveClient(BuildContext context) async {
    return await coordinator.confirmMoveClient(context);
  }

  Future<bool> moveClient(int clientId, LatLng point) async {
    final updatedClient = await interactor.moveClient(clientId, point);
    if (updatedClient == null) return false;

    final index = logic.clients.indexWhere((c) => c['id'] == clientId);
    if (index >= 0) {
      final updatedClients = List<Map<String, dynamic>>.from(logic.clients);
      updatedClients[index] = updatedClient;
      logic.clients = updatedClients;
    }

    logic.selectedClient = updatedClient;
    mapController.move(point, mapController.camera.zoom);
    notifyListeners();
    return true;
  }

  Future<void> handleMapTap(BuildContext context, LatLng point) async {
    if (viewState.moveClientMode && viewState.movingClientId != null) {
      final clientId = viewState.movingClientId!;
      final confirm = await confirmMoveClient(context);
      if (!confirm) return;

      try {
        final moved = await moveClient(clientId, point);
        onEvent?.call('Ubicación del cliente actualizada');
        if (!moved) return;
      } catch (error) {
        onEvent?.call('No se pudo actualizar la ubicacion: $error');
      } finally {
        viewState.stopMoveClient();
      }
      return;
    }

    if (logic.followMode) return;

    await handleAddClientTap(context, point);
  }

  Future<void> stopSession() async {
    await logic.stopSession();
  }

  Future<bool> confirmBrokenOrder(BuildContext context) async {
    return await coordinator.confirmBrokenOrder(context);
  }

  Future<bool> confirmIncompleteRoute(BuildContext context) async {
    return await coordinator.confirmIncompleteRoute(context);
  }

  Future<void> updateRouteOrderFromVisitedSession(
    int sessionId,
    int route,
    int frequency,
  ) async {
    await interactor.updateRouteOrderFromVisitedSession(
      sessionId,
      route,
      frequency,
    );
  }

  Future<void> deleteSession(int sessionId) async {
    await interactor.deleteSession(sessionId);
  }

  @override
  void dispose() {
    logic.removeListener(_onLogicChanged);
    viewState.removeListener(notifyListeners);
    _positionSubscription?.cancel();
    super.dispose();
  }

  void _onLogicChanged() {
    if (_shouldBootstrapRoutes()) {
      _loadRoutes();
    }

    if (_focusClientId != null && !_focusedClientSelected) {
      final client = logic.clients
          .where((c) => c['id'] == _focusClientId)
          .toList();

      if (client.isNotEmpty) {
        logic.selectedClient = client.first;
        _focusedClientSelected = true;
      }
    }

    notifyListeners();
  }

  bool _shouldBootstrapRoutes() {
    return logic.activeRoute == null &&
        viewState.availableRoutes.isEmpty &&
        logic.clients.isNotEmpty;
  }
}
