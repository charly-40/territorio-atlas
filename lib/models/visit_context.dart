import 'package:latlong2/latlong.dart';

class VisitContext {
  final Map<String, dynamic>? client;

  final int? route;

  final int? frequency;

  final bool followMode;

  final bool automaticDetection;

  final int? sessionId;

  final LatLng? currentPosition;

  const VisitContext({
    required this.client,
    required this.route,
    required this.frequency,
    required this.followMode,
    required this.automaticDetection,
    required this.sessionId,
    required this.currentPosition,
  });

  int? get customerId => client?['id'] as int?;

  String get routeAsString => route?.toString() ?? '';
}
