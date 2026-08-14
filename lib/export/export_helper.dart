import 'dart:io';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import 'package:open_filex/open_filex.dart';

import '../services/portable_backup_service.dart';

class ExportHelper {
  // ================= DIRECTORIO INTERNO SEGURO =================

  static Future<Directory> getExportDir() async {
    final base = Directory('/storage/emulated/0/Documents');

    final dir = Directory('${base.path}/atlas');

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    return dir;
  }

  // ================= EXPORTACIÓN GENERAL XLSX =================

  static Future<File> exportGeneralXLSX(
    List<Map<String, dynamic>> clients,
  ) async {
    final excel = Excel.createExcel();
    final sheet = excel['Clientes'];

    sheet.appendRow([
      'external_id',
      'business_name',
      'colonia',
      'latitude',
      'longitude',
      'frequency',
      'route_order',
    ]);

    for (var c in clients) {
      sheet.appendRow([
        c['external_id'] ?? '',
        c['business_name'] ?? '',
        c['colonia'] ?? '',
        c['lat'] ?? '',
        c['lng'] ?? '',
        c['frequency'] ?? '',
        c['route_order'] ?? '',
      ]);
    }

    final dir = await getExportDir();
    final now = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

    final file = File('${dir.path}/atlas_export_$now.xlsx');

    final bytes = excel.encode();

    await file.writeAsBytes(bytes!);

    return file;
  }

  // ================= COMPARTIR ARCHIVO =================

  static Future<void> shareFile(File file) async {
    await Share.shareXFiles([
      XFile(file.path),
    ], text: 'Exportación Territorio Atlas');
  }

  // ================= ABRIR ARCHIVO =================

  static Future<void> openFile(File file) async {
    await OpenFilex.open(file.path);
  }

  // ================= MENU ABRIR O COMPARTIR =================

  static Future<void> openOrShare(BuildContext context, File file) async {
    final option = await showModalBottomSheet<String>(
      context: context,
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: const Text("Abrir archivo"),
                onTap: () => Navigator.pop(context, "open"),
              ),

              ListTile(
                leading: const Icon(Icons.share),
                title: const Text("Compartir archivo"),
                onTap: () => Navigator.pop(context, "share"),
              ),
            ],
          ),
        );
      },
    );

    if (option == "open") {
      await openFile(file);
    }

    if (option == "share") {
      await shareFile(file);
    }
  }

  // ================= CSV =================

  static Future<File> exportCSV(int sessionId, List<LatLng> points) async {
    final buffer = StringBuffer();

    buffer.writeln('lat,lng');

    for (var p in points) {
      buffer.writeln('${p.latitude},${p.longitude}');
    }

    final dir = await getExportDir();
    final file = File('${dir.path}/route_$sessionId.csv');

    return file.writeAsString(buffer.toString());
  }

  // ================= KML =================

  static Future<File> exportKML(int sessionId, List<LatLng> points) async {
    final buffer = StringBuffer();

    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<kml xmlns="http://www.opengis.net/kml/2.2">');
    buffer.writeln('<Document>');
    buffer.writeln('<Placemark>');
    buffer.writeln('<LineString>');
    buffer.writeln('<coordinates>');

    for (var p in points) {
      buffer.writeln('${p.longitude},${p.latitude},0');
    }

    buffer.writeln('</coordinates>');
    buffer.writeln('</LineString>');
    buffer.writeln('</Placemark>');
    buffer.writeln('</Document>');
    buffer.writeln('</kml>');

    final dir = await getExportDir();
    final file = File('${dir.path}/route_$sessionId.kml');

    return file.writeAsString(buffer.toString());
  }

  // ================= GPX =================

  static Future<File> exportGPX(int sessionId, List<LatLng> points) async {
    final buffer = StringBuffer();

    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<gpx version="1.1" creator="TerritorioAtlas">');
    buffer.writeln('<trk><trkseg>');

    for (var p in points) {
      buffer.writeln(
        '<trkpt lat="${p.latitude}" lon="${p.longitude}"></trkpt>',
      );
    }

    buffer.writeln('</trkseg></trk>');
    buffer.writeln('</gpx>');

    final dir = await getExportDir();
    final file = File('${dir.path}/route_$sessionId.gpx');

    return file.writeAsString(buffer.toString());
  }

  // ================= BACKUP BASE DE DATOS =================

  static Future<File> exportDatabaseBackup() async {
    return _exportConsistentDatabaseBackup();
  }

  static Future<File> _exportConsistentDatabaseBackup() async {
    final service = PortableBackupService();
    final backup = await service.createTemporaryBackup();
    final dir = await getExportDir();
    final backupFile = File('${dir.path}/${backup.suggestedName}');

    try {
      await backup.file.copy(backupFile.path);
      await service.validateBackupFile(
        backupFile,
        requireCurrentSchemaTables: true,
      );
      return backupFile;
    } finally {
      if (await backup.file.exists()) {
        await backup.file.delete();
      }
    }
  }

  @Deprecated(
    'Usar exportDatabaseBackup(), que genera una copia SQLite validada.',
  )
  static Future<File> legacyExportDatabaseBackup() async {
    final dbDir = await getDatabasesPath();

    final dbFile = File('$dbDir/atlas.db');

    if (!await dbFile.exists()) {
      throw Exception("No se encontró la base de datos");
    }

    final dir = await getExportDir();

    final now = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

    final backupFile = File('${dir.path}/atlas_backup_$now.db');

    await dbFile.copy(backupFile.path);

    return backupFile;
  }
  // ================= EXPORT CLIENTES CSV =================

  static Future<File> exportClientsCSV(
    List<Map<String, dynamic>> clients,
  ) async {
    final dir = await getExportDir();

    final buffer = StringBuffer();

    buffer.writeln(
      "external_id,business_name,colonia,latitude,longitude,frequency,route_order",
    );

    for (var c in clients) {
      buffer.writeln(
        "${c['external_id'] ?? ''},"
        "${c['business_name'] ?? ''},"
        "${c['colonia'] ?? ''},"
        "${c['lat'] ?? ''},"
        "${c['lng'] ?? ''},"
        "${c['frequency'] ?? ''},"
        "${c['route_order'] ?? ''}",
      );
    }

    final file = File("${dir.path}/clients.csv");

    await file.writeAsString(buffer.toString());

    return file;
  }

  //////////////////////////////////////////////////////////

  // ================= EXPORT CLIENTES KML =================

  static Future<File> exportClientsKML(
    List<Map<String, dynamic>> clients,
  ) async {
    final dir = await getExportDir();

    final buffer = StringBuffer();

    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<kml xmlns="http://www.opengis.net/kml/2.2">');
    buffer.writeln('<Document>');

    for (var c in clients) {
      if (c['lat'] == null || c['lng'] == null) continue;

      buffer.writeln('<Placemark>');
      buffer.writeln('<name>${c['business_name'] ?? ''}</name>');
      buffer.writeln('<Point>');
      buffer.writeln('<coordinates>${c['lng']},${c['lat']},0</coordinates>');
      buffer.writeln('</Point>');
      buffer.writeln('</Placemark>');
    }

    buffer.writeln('</Document>');
    buffer.writeln('</kml>');

    final file = File("${dir.path}/clients.kml");

    await file.writeAsString(buffer.toString());

    return file;
  }

  //////////////////////////////////////////////////////////

  // ================= EXPORT CLIENTES GPX =================

  static Future<File> exportClientsGPX(
    List<Map<String, dynamic>> clients,
  ) async {
    final dir = await getExportDir();

    final buffer = StringBuffer();

    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<gpx version="1.1" creator="TerritorioAtlas">');

    for (var c in clients) {
      if (c['lat'] == null || c['lng'] == null) continue;

      buffer.writeln(
        '<wpt lat="${c['lat']}" lon="${c['lng']}"><name>${c['business_name'] ?? ''}</name></wpt>',
      );
    }

    buffer.writeln('</gpx>');

    final file = File("${dir.path}/clients.gpx");

    await file.writeAsString(buffer.toString());

    return file;
  }
  // ================= KML CLIENTES + RUTA =================

  static Future<File> exportRouteWithClientsKML(
    int sessionId,
    List<LatLng> points,
    List<Map<String, dynamic>> clients,
  ) async {
    final dir = await getExportDir();

    final buffer = StringBuffer();

    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<kml xmlns="http://www.opengis.net/kml/2.2">');
    buffer.writeln('<Document>');

    buffer.writeln('<name>Territorio Atlas</name>');
    if (points.isNotEmpty) {
      final p = points.first;

      buffer.writeln('<LookAt>');
      buffer.writeln('<longitude>${p.longitude}</longitude>');
      buffer.writeln('<latitude>${p.latitude}</latitude>');
      buffer.writeln('<altitude>0</altitude>');
      buffer.writeln('<range>2000</range>');
      buffer.writeln('<tilt>0</tilt>');
      buffer.writeln('<heading>0</heading>');
      buffer.writeln('</LookAt>');
    }

    // ================= CLIENTES =================

    buffer.writeln('<Folder>');
    buffer.writeln('<name>Clientes</name>');

    for (var c in clients) {
      if (c['lat'] == null || c['lng'] == null) continue;

      buffer.writeln('<Placemark>');
      buffer.writeln('<name>${c['business_name'] ?? ''}</name>');

      buffer.writeln('<Point>');
      buffer.writeln('<coordinates>${c['lng']},${c['lat']},0</coordinates>');
      buffer.writeln('</Point>');

      buffer.writeln('</Placemark>');
    }

    buffer.writeln('</Folder>');

    // ================= RUTA =================

    buffer.writeln('<Folder>');
    buffer.writeln('<name>Ruta recorrida</name>');

    buffer.writeln('<Placemark>');
    buffer.writeln('<LineString>');
    buffer.writeln('<coordinates>');

    for (var p in points) {
      buffer.writeln('${p.longitude},${p.latitude},0');
    }

    buffer.writeln('</coordinates>');
    buffer.writeln('</LineString>');
    buffer.writeln('</Placemark>');

    buffer.writeln('</Folder>');

    buffer.writeln('</Document>');
    buffer.writeln('</kml>');

    final file = File("${dir.path}/route_clients_$sessionId.kml");

    await file.writeAsString(buffer.toString());

    return file;
  }
}
