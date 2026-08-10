import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../dao/client_dao.dart';
import '../dao/point_dao.dart';
import '../dao/session_dao.dart';
import '../export/export_helper.dart';
import '../utils/backup_helper.dart';
import '../utils/restore_helper.dart';
import '../services/operation_context_service.dart';
import 'history_coordinator.dart';

class HistoryController extends ChangeNotifier {
  final HistoryCoordinator coordinator;

  List<Map<String, dynamic>> sessions = [];
  void Function(String message)? onEvent;

  HistoryController({HistoryCoordinator? coordinator})
      : coordinator = coordinator ?? HistoryCoordinator();

  Future<void> loadSessions() async {
    sessions = await SessionDao().getSessions(
      route: OperationContextService.activeRoute,
      frequency: OperationContextService.activeFrequency,
    );
    notifyListeners();
  }

  Future<void> handleBackupDatabase() async {
    try {
      await BackupHelper.backupDatabase();
      onEvent?.call('Backup creado');
    } catch (e) {
      onEvent?.call('Error backup: $e');
    }
  }

  Future<void> handleExportOptions(BuildContext context, int sessionId) async {
    final option = await coordinator.chooseExportOption(context);
    if (!context.mounted || option == null) return;

    try {
      switch (option) {
        case HistoryExportOption.csv:
          await _exportCSV(context, sessionId);
          break;
        case HistoryExportOption.kml:
          await _exportKML(context, sessionId);
          break;
        case HistoryExportOption.gpx:
          await _exportGPX(context, sessionId);
          break;
        case HistoryExportOption.json:
          await _exportJSONFile(context, sessionId);
          break;
        case HistoryExportOption.routeKml:
          await _exportRouteClientsKML(context, sessionId);
          break;
      }
    } catch (e) {
      onEvent?.call('Error: $e');
    }
  }

  Future<File> _exportJSON(int sessionId) async {
    final data = await SessionDao().exportSession(sessionId);
    final json = jsonEncode(data);
    final dir = await ExportHelper.getExportDir();

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final file = File('${dir.path}/session_$sessionId.json');
    return file.writeAsString(json);
  }

  Future<void> _exportCSV(BuildContext context, int sessionId) async {
    final raw = await PointDao().getRoutePointsRaw(sessionId);
    final points = raw
        .map((e) => LatLng(e['lat'] as double, e['lng'] as double))
        .toList();
    final file = await ExportHelper.exportCSV(sessionId, points);
    if (!context.mounted) return;
    await ExportHelper.openOrShare(context, file);
  }

  Future<void> _exportKML(BuildContext context, int sessionId) async {
    final raw = await PointDao().getRoutePointsRaw(sessionId);
    final points = raw
        .map((e) => LatLng(e['lat'] as double, e['lng'] as double))
        .toList();
    final file = await ExportHelper.exportKML(sessionId, points);
    if (!context.mounted) return;
    await ExportHelper.openOrShare(context, file);
  }

  Future<void> _exportGPX(BuildContext context, int sessionId) async {
    final raw = await PointDao().getRoutePointsRaw(sessionId);
    final points = raw
        .map((e) => LatLng(e['lat'] as double, e['lng'] as double))
        .toList();
    final file = await ExportHelper.exportGPX(sessionId, points);
    if (!context.mounted) return;
    await ExportHelper.openOrShare(context, file);
  }

  Future<void> _exportJSONFile(BuildContext context, int sessionId) async {
    final file = await _exportJSON(sessionId);
    if (!context.mounted) return;
    await ExportHelper.openOrShare(context, file);
  }

  Future<void> _exportRouteClientsKML(BuildContext context, int sessionId) async {
    final raw = await PointDao().getRoutePointsRaw(sessionId);
    final points = raw
        .map((e) => LatLng(e['lat'] as double, e['lng'] as double))
        .toList();
    final route = OperationContextService.activeRoute;
    final frequency = OperationContextService.activeFrequency;
    final clients = route != null && frequency != null
        ? await ClientDao().getClientsForGeneralExportByOperation(
            route: route,
            frequency: frequency,
          )
        : await ClientDao().getClientsForGeneralExport();

    final file = await ExportHelper.exportRouteWithClientsKML(
      sessionId,
      points,
      clients,
    );

    if (!context.mounted) return;
    await ExportHelper.openOrShare(context, file);
  }

  Future<void> handleDeleteSession(
    BuildContext context,
    int sessionId,
  ) async {
    final ok = await coordinator.confirmDeleteSession(context);
    if (!ok) return;

    try {
      await BackupHelper.backupDatabase();
      await SessionDao().deleteSession(sessionId);
      await loadSessions();
      onEvent?.call('Sesión eliminada');
    } catch (e) {
      onEvent?.call('Error: $e');
    }
  }

  Future<bool> handleRestoreBackup(BuildContext context) async {
    final backups = await RestoreHelper.listBackups();
    if (backups.isEmpty) {
      onEvent?.call('No hay backups disponibles');
      return false;
    }

    if (!context.mounted) return false;
    final selected = await coordinator.chooseBackupFile(context, backups);
    if (!context.mounted || selected == null) return false;

    final ok = await coordinator.confirmRestoreBackup(
      context,
      selected.path.split('/').last,
    );
    if (!ok) return false;

    try {
      await RestoreHelper.restoreFromFile(selected);
      onEvent?.call('Backup restaurado');
      return true;
    } catch (e) {
      onEvent?.call('Error: $e');
      return false;
    }
  }

}
