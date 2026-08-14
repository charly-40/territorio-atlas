import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../services/client_repository.dart';
import '../services/daily_tracking_service.dart';
import '../services/follow_mode_service.dart';
import '../services/guide_service.dart';
import '../services/operational_learning_service.dart';
import '../services/operation_context_service.dart';
import '../services/session_repository.dart';
import '../services/visit_registration_service.dart';
import 'package:flutter_map/flutter_map.dart';
import '../models/visit_context.dart';

class MapControllerLogic extends ChangeNotifier {
  final ClientRepository _clientRepository;
  final SessionRepository _sessionRepository;
  final FollowModeService _followModeService;
  final OperationalLearningService _operationalLearningService;
  final VisitRegistrationService _visitRegistrationService;

  MapControllerLogic({
    ClientRepository? clientRepository,
    SessionRepository? sessionRepository,
    FollowModeService? followModeService,
    OperationalLearningService? operationalLearningService,
    VisitRegistrationService? visitRegistrationService,
  }) : _clientRepository = clientRepository ?? ClientRepository(),
       _sessionRepository = sessionRepository ?? SessionRepository(),
       _followModeService = followModeService ?? FollowModeService(),
       _operationalLearningService =
           operationalLearningService ?? OperationalLearningService(),
       _visitRegistrationService =
           visitRegistrationService ?? VisitRegistrationService();

  bool followMode = false;
  int? activeFrequency;
  int? activeRoute;

  bool isTracking = false;
  bool isPaused = false;

  int? currentSessionId;

  LatLng? currentPosition;
  LatLng? _lastStablePosition;
  DateTime? _lastUpdateTime;

  List<LatLng> routePoints = [];
  List<Map<String, dynamic>> clients = [];

  List<int> visitedToday = [];
  List<int> visitedSession = [];

  List<int> selectedGuideSessions = [];
  List<Polyline> guidePolylines = [];

  Map<String, dynamic>? selectedClient;
  bool automaticDetection = false;
  Function(String message)? onEvent;

  // ================= INIT =================

  Future<void> initialize({
    required bool follow,
    required int? frequency,
    int? route,
  }) async {
    followMode = follow;
    activeFrequency = frequency ?? OperationContextService.activeFrequency;
    activeRoute = route ?? OperationContextService.activeRoute;

    await loadClients();

    if (!followMode) {
      await _checkActiveSession();
    }
    if (followMode) {
      var existing = await _sessionRepository.getActiveTrackingSession(
        route: activeRoute,
        frequency: activeFrequency,
      );

      if (existing != null && !_isSessionFromToday(existing)) {
        await _sessionRepository.closeSession(existing['id'] as int);
        existing = null;
      }

      if (existing != null) {
        currentSessionId = existing['id'];
        visitedSession = await _sessionRepository.getVisitedClientIds(
          currentSessionId!,
        );
        isTracking = true;
      } else {
        final id = await _sessionRepository.insertTrackingSession(
          "Ruta automática",
          route: activeRoute,
          frequency: activeFrequency,
        );

        currentSessionId = id;
        visitedSession.clear();
        isTracking = true;
      }
    }
  }

  bool _isSessionFromToday(Map<String, dynamic> session) {
    final startTime = DateTime.tryParse(
      session['start_time']?.toString() ?? '',
    );
    if (startTime == null) return false;

    final now = DateTime.now();
    return startTime.year == now.year &&
        startTime.month == now.month &&
        startTime.day == now.day;
  }

  // ================= CLIENTES =================

  Future<void> loadClients() async {
    debugPrint(
      'loadClients: activeRoute=$activeRoute, activeFrequency=$activeFrequency',
    );

    final selectedId = selectedClient?['id'] as int?;

    List<Map<String, dynamic>> data;

    // 1. Cargar clientes
    if (activeRoute != null && activeFrequency != null) {
      data = await _clientRepository.getClientsByOperation(
        route: activeRoute!,
        frequency: activeFrequency!,
      );
    } else if (activeRoute != null) {
      data = await _clientRepository.getClientsByRoute(activeRoute!);
    } else {
      data = await _clientRepository.getClients();
    }

    // 2. Si es modo seguimiento y hay frecuencia activa, filtrar por frecuencia
    if (activeFrequency != null) {
      data = data.where((c) => c['frequency'] == activeFrequency).toList();
      debugPrint(
        'loadClients: después de filtro por frecuencia = ${data.length}',
      );

      // Actualizar visitados de hoy para esta frecuencia
      final visitedForFrequency = await DailyTrackingService.getVisitedToday(
        frequency: activeFrequency!,
      );
      final clientIds = data.map((c) => c['id'] as int).toSet();
      visitedToday = visitedForFrequency
          .where((clientId) => clientIds.contains(clientId))
          .toList();
      debugPrint('loadClients: visitedToday = $visitedToday');
    } else {
      // Si no es modo seguimiento, aseguramos que visitedToday esté vacío
      visitedToday = [];
    }

    final matchingSelected = selectedId == null
        ? null
        : data.where((c) => c['id'] == selectedId).toList();
    selectedClient = matchingSelected != null && matchingSelected.isNotEmpty
        ? matchingSelected.first
        : null;
    clients = data;
    debugPrint('loadClients: clients final = ${clients.length}');

    notifyListeners();
  }

  Future<void> setActiveRoute(int route) async {
    activeRoute = route;
    activeFrequency ??= OperationContextService.activeFrequency;
    await loadClients();
  }

  void resumeTracking() {
    if (isTracking && isPaused) {
      isPaused = false;
      notifyListeners();
    }
  }

  void pauseTracking() {
    if (isTracking && !isPaused) {
      isPaused = true;
      notifyListeners();
    }
  }

  Future<void> manualVisitClient(Map<String, dynamic> client) async {
    await manualVisit(client);
  }

  // ================= SESIONES =================

  Future<void> _checkActiveSession() async {
    final session = await _sessionRepository.getActiveTrackingSession(
      route: activeRoute,
      frequency: activeFrequency,
    );

    if (session != null) {
      currentSessionId = session['id'];

      visitedSession = await _sessionRepository.getVisitedClientIds(
        currentSessionId!,
      );

      notifyListeners();
    }
  }

  Future<void> startSession(String name) async {
    final id = await _sessionRepository.insertTrackingSession(
      name,
      route: activeRoute,
      frequency: activeFrequency,
    );

    currentSessionId = id;
    isTracking = true;
    isPaused = false;
    routePoints.clear();
    visitedSession.clear();

    notifyListeners();
  }

  Future<void> stopSession() async {
    if (currentSessionId == null) return;

    await _sessionRepository.closeSession(currentSessionId!);

    currentSessionId = null;
    isTracking = false;
    isPaused = false;
    visitedSession.clear();

    notifyListeners();
  }

  // ================= GPS =================

  Future<void> onLocationUpdate(LatLng newPos) async {
    // ================= FILTRO GPS =================

    if (_lastStablePosition != null) {
      final distance = const Distance().as(
        LengthUnit.Meter,
        _lastStablePosition!,
        newPos,
      );

      final now = DateTime.now();

      // calcular tiempo entre puntos
      final seconds = _lastUpdateTime != null
          ? now.difference(_lastUpdateTime!).inMilliseconds / 1000
          : 0;

      if (seconds > 0) {
        final speed = (distance / seconds) * 3.6; // km/h

        // ❌ ignorar solo si es físicamente imposible
        if (speed > 150) {
          return;
        }
      }

      _lastUpdateTime = now;
    } else {
      _lastUpdateTime = DateTime.now();
    }

    // guardar como posición válida
    _lastStablePosition = newPos;
    currentPosition = newPos;

    if (followMode && activeFrequency != null) {
      final result = await _followModeService.processLocation(
        newPos: newPos,
        clients: clients,
        registeredClientIds: visitedSession,
      );

      if (result.selectedClient != null) {
        selectedClient = result.selectedClient;
        automaticDetection = true;
      }

      if (result.shouldRegister && result.selectedClient != null) {
        final clientId = result.selectedClient!['id'] as int;
        final registration = await _visitRegistrationService.registerVisit(
          clientId: clientId,
          frequency: activeFrequency!,
          visitedToday: visitedToday,
          sessionId: currentSessionId,
        );

        visitedToday = registration.visitedToday;
        if (!visitedSession.contains(clientId)) {
          visitedSession.add(clientId);
        }
        onEvent?.call('Cliente registrado');
      }
    }

    if (isTracking && !isPaused && currentSessionId != null) {
      routePoints.add(newPos);

      await _sessionRepository.insertPoint(currentSessionId!, newPos);
    }

    notifyListeners();
  }

  // ================= GUÍAS =================

  Future<void> loadGuideSessions(List<int> sessionIds) async {
    guidePolylines = await GuideService.buildGuidePolylines(sessionIds);

    selectedGuideSessions = sessionIds;

    notifyListeners();
  }

  // ================= VISITA MANUAL =================

  Future<void> manualVisit(Map<String, dynamic> client) async {
    selectedClient = client;
    automaticDetection = false;

    notifyListeners();
  }

  // ================= VALIDAR ORDEN =================

  Future<bool> didBreakRouteOrder() async {
    if (currentSessionId == null) return false;

    final visited = await _sessionRepository.getVisitedClientsOrdered(
      currentSessionId!,
    );

    if (visited.length < 2) return false;

    return _operationalLearningService.didBreakRouteOrder(
      clients: clients,
      visitedClientIds: visited,
    );
  }

  Future<bool> isRouteCompleted() async {
    if (activeFrequency == null || currentSessionId == null) return false;

    final requiredClientIds = clients
        .where((c) => c['frequency'] == activeFrequency)
        .map((c) => c['id'] as int)
        .toSet();

    if (requiredClientIds.isEmpty) return false;

    final sessionVisited = await _sessionRepository.getVisitedClientIds(
      currentSessionId!,
    );

    return requiredClientIds.every(sessionVisited.contains);
  }

  VisitContext get currentContext {
    return VisitContext(
      client: selectedClient,
      route: activeRoute,
      frequency: activeFrequency,
      followMode: followMode,
      automaticDetection: automaticDetection,
      sessionId: currentSessionId,
      currentPosition: currentPosition,
    );
  }
}
