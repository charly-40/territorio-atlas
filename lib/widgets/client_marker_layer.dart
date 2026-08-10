import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class ClientMarkerLayer extends StatefulWidget {
  final List<Map<String, dynamic>> clients;
  final bool followMode;
  final List<int> visitedToday;
  final List<int> visitedSession;
  final int? selectedClientId;
  final Color Function(int) getColor;
  final Function(Map<String, dynamic>) onTap;
  final Function(Map<String, dynamic>)? onDoubleTap;

  const ClientMarkerLayer({
    super.key,
    required this.clients,
    required this.followMode,
    required this.visitedToday,
    required this.visitedSession,
    required this.selectedClientId,
    required this.getColor,
    required this.onTap,
    this.onDoubleTap,
  });

  @override
  State<ClientMarkerLayer> createState() => _ClientMarkerLayerState();
}

class _ClientMarkerLayerState extends State<ClientMarkerLayer> {
  List<Marker> _markers = [];
  String _lastMarkerSignature = '';

  @override
  void initState() {
    super.initState();
    _buildMarkers();
    _lastMarkerSignature = _markerSignature();
  }

  @override
  void didUpdateWidget(ClientMarkerLayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    final signature = _markerSignature();

    if (signature != _lastMarkerSignature) {
      _buildMarkers();
      _lastMarkerSignature = signature;
    }
  }

  String _markerSignature() {
    final buffer = StringBuffer()
      ..write(widget.followMode)
      ..write('|selected:')
      ..write(widget.selectedClientId)
      ..write('|today:')
      ..write(widget.visitedToday.join(','))
      ..write('|session:')
      ..write(widget.visitedSession.join(','));

    for (final c in widget.clients) {
      buffer
        ..write('|')
        ..write(c['id'])
        ..write(':')
        ..write(c['lat'])
        ..write(',')
        ..write(c['lng'])
        ..write(',')
        ..write(c['frequency'])
        ..write(',')
        ..write(c['has_fridge'])
        ..write(',')
        ..write(c['has_display'])
        ..write(',')
        ..write(c['has_cooler'])
        ..write(',')
        ..write(c['has_tables']);
    }

    return buffer.toString();
  }

  void _buildMarkers() {
    _markers = widget.clients.map((c) {
      Color baseColor = widget.getColor(c['frequency'] ?? 0);

      bool isSelected = widget.selectedClientId == c['id'];

      if (isSelected) {
        baseColor = Colors.purple;
      }

      if (widget.followMode) {
        if (widget.visitedToday.contains(c['id'])) {
          baseColor = Colors.purple;
        }
      } else {
        if (widget.visitedSession.contains(c['id'])) {
          baseColor = Colors.purple;
        }
      }

      return Marker(
        point: LatLng(
          (c['lat'] as num).toDouble(),
          (c['lng'] as num).toDouble(),
        ),
        width: 50,
        height: 50,
        child: GestureDetector(
          onTap: () => widget.onTap(c),
          onDoubleTap: () {
            if (!widget.followMode) return;

            if (widget.onDoubleTap != null) {
              widget.onDoubleTap!(c);
            }
          },
          child: Stack(
            alignment: Alignment.center,
            children: [
              ..._buildResourceRings(c),

              const Icon(Icons.location_on, size: 38, color: Colors.white),

              Icon(Icons.location_on, size: 28, color: baseColor),
            ],
          ),
        ),
      );
    }).toList();
  }

  List<Widget> _buildResourceRings(Map<String, dynamic> c) {
    List<Color> borders = [];

    if (c['has_fridge'] == 1) borders.add(Colors.red);
    if (c['has_display'] == 1) borders.add(Colors.blue);
    if (c['has_cooler'] == 1) borders.add(Colors.white);
    if (c['has_tables'] == 1) borders.add(Colors.black);

    return List.generate(borders.length, (i) {
      return Container(
        width: 50.0 - (i * 8),
        height: 50.0 - (i * 8),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: borders[i], width: 3),
          color: Colors.transparent,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return MarkerLayer(markers: _markers);
  }
}
