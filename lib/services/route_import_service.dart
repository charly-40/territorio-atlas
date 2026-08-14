import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:latlong2/latlong.dart';

import 'operation_context_service.dart';
import 'session_repository.dart';

enum RouteImportFormat { kml, kmz }

class RouteImportService {
  final SessionRepository _sessionRepository;

  RouteImportService({SessionRepository? sessionRepository})
    : _sessionRepository = sessionRepository ?? SessionRepository();

  Future<String> importRoute() async {
    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;

    if (route == null || frequency == null) {
      return 'Selecciona una ruta y frecuencia antes de importar recorridos.';
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['kml', 'kmz'],
    );

    if (result == null) {
      return 'Importacion cancelada';
    }

    final picked = result.files.single;
    final format = _formatFromFileName(picked.name);
    if (format == null) {
      return 'Solo se permiten archivos KML o KMZ.';
    }

    final bytes = await _readPickedFile(picked);
    final points = _parseBytes(bytes, format);

    if (points.isEmpty) {
      return 'El archivo no contiene puntos validos de recorrido.';
    }

    final name = _sessionName(picked.name, format);
    final sessionId = await _sessionRepository.insertGuideSession(
      name,
      route: route,
      frequency: frequency,
    );

    for (final point in points) {
      await _sessionRepository.insertPoint(sessionId, point);
    }

    await _sessionRepository.closeSession(sessionId);

    return '''
Recorrido importado correctamente

Sesion: $name
Ruta: $route
Frecuencia: $frequency
Puntos: ${points.length}
''';
  }

  List<LatLng> _parseBytes(List<int> bytes, RouteImportFormat format) {
    switch (format) {
      case RouteImportFormat.kml:
        return _parseKml(utf8.decode(bytes, allowMalformed: true));
      case RouteImportFormat.kmz:
        return _parseKmz(bytes);
    }
  }

  List<LatLng> _parseKmz(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    for (final entry in archive) {
      if (!entry.isFile || !entry.name.toLowerCase().endsWith('.kml')) {
        continue;
      }

      final content = entry.content;
      final kmlBytes = content is List<int>
          ? content
          : utf8.encode(content.toString());
      final points = _parseKml(utf8.decode(kmlBytes, allowMalformed: true));
      if (points.isNotEmpty) return points;
    }

    return [];
  }

  List<LatLng> _parseKml(String kml) {
    final points = <LatLng>[];

    final coordinatesPattern = RegExp(
      r'<(?:\w+:)?coordinates[^>]*>([\s\S]*?)</(?:\w+:)?coordinates>',
      caseSensitive: false,
    );

    for (final match in coordinatesPattern.allMatches(kml)) {
      final body = match.group(1) ?? '';
      for (final token in body.split(RegExp(r'\s+'))) {
        final point = _parseKmlCoordinate(token);
        if (point != null) points.add(point);
      }
    }

    final gxCoordPattern = RegExp(
      r'<gx:coord[^>]*>([\s\S]*?)</gx:coord>',
      caseSensitive: false,
    );

    for (final match in gxCoordPattern.allMatches(kml)) {
      final values = (match.group(1) ?? '').trim().split(RegExp(r'\s+'));
      if (values.length < 2) continue;

      final lng = double.tryParse(values[0]);
      final lat = double.tryParse(values[1]);
      if (_validLatLng(lat, lng)) {
        points.add(LatLng(lat!, lng!));
      }
    }

    return _removeConsecutiveDuplicates(points);
  }

  LatLng? _parseKmlCoordinate(String raw) {
    final token = raw.trim();
    if (token.isEmpty) return null;

    final parts = token.split(',');
    if (parts.length < 2) return null;

    final lng = double.tryParse(parts[0].trim());
    final lat = double.tryParse(parts[1].trim());

    if (!_validLatLng(lat, lng)) return null;
    return LatLng(lat!, lng!);
  }

  String _extensionFor(RouteImportFormat format) {
    switch (format) {
      case RouteImportFormat.kml:
        return 'kml';
      case RouteImportFormat.kmz:
        return 'kmz';
    }
  }

  RouteImportFormat? _formatFromFileName(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.kml')) return RouteImportFormat.kml;
    if (lower.endsWith('.kmz')) return RouteImportFormat.kmz;
    return null;
  }

  String _sessionName(String fileName, RouteImportFormat format) {
    final cleaned = fileName.trim().isEmpty ? _extensionFor(format) : fileName;
    return 'Importado $cleaned';
  }

  Future<List<int>> _readPickedFile(PlatformFile picked) async {
    if (picked.bytes != null) return picked.bytes!;

    final path = picked.path;
    if (path == null) {
      throw Exception('No se pudo leer el archivo seleccionado');
    }

    return File(path).readAsBytes();
  }

  bool _validLatLng(double? lat, double? lng) {
    return lat != null &&
        lng != null &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  List<LatLng> _removeConsecutiveDuplicates(List<LatLng> points) {
    final result = <LatLng>[];

    for (final point in points) {
      if (result.isEmpty ||
          result.last.latitude != point.latitude ||
          result.last.longitude != point.longitude) {
        result.add(point);
      }
    }

    return result;
  }
}
