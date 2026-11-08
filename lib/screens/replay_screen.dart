import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../controllers/replay_controller.dart';

class ReplayScreen extends StatefulWidget {
  final int sessionId;

  const ReplayScreen({super.key, required this.sessionId});

  @override
  State<ReplayScreen> createState() => _ReplayScreenState();
}

class _ReplayScreenState extends State<ReplayScreen> {
  final MapController _mapController = MapController();
  late final ReplayController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ReplayController(widget.sessionId);
    _controller.addListener(_onControllerChanged);
    _controller.loadRoute();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Ruta ${widget.sessionId}')),
      body: _controller.loading
          ? const Center(child: CircularProgressIndicator())
          : FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _controller.routePoints.isNotEmpty
                    ? _controller.routePoints.first
                    : const LatLng(19.4326, -99.1332),
                initialZoom: 15,
              ),
              children: [
                TileLayer(
                  tileProvider: NetworkTileProvider(
                    headers: {
                      'Referer': 'https://www.openstreetmap.org/',
                      'User-Agent':
                          'TerritorioAtlas/1.1.1 (contact: jcvv40@gmail.com)',
                    },
                  ),
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.tracker_osm',
                ),
                if (_controller.routePoints.isNotEmpty)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _controller.routePoints,
                        color: Colors.blue,
                        strokeWidth: 4,
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
}
