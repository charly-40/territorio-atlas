import 'dart:io';

import 'package:flutter/material.dart';

enum HistoryExportOption { csv, kml, gpx, json, routeKml }

enum BackupDeliveryOption { save, share }

class HistoryCoordinator {
  Future<HistoryExportOption?> chooseExportOption(BuildContext context) async {
    return await showDialog<HistoryExportOption>(
      context: context,
      builder: (_) {
        return SimpleDialog(
          title: const Text('Exportar sesión'),
          children: [
            SimpleDialogOption(
              child: const Text('CSV'),
              onPressed: () => Navigator.pop(context, HistoryExportOption.csv),
            ),
            SimpleDialogOption(
              child: const Text('Google Earth (Ruta + Clientes)'),
              onPressed: () =>
                  Navigator.pop(context, HistoryExportOption.routeKml),
            ),
            SimpleDialogOption(
              child: const Text('KML'),
              onPressed: () => Navigator.pop(context, HistoryExportOption.kml),
            ),
            SimpleDialogOption(
              child: const Text('GPX'),
              onPressed: () => Navigator.pop(context, HistoryExportOption.gpx),
            ),
            SimpleDialogOption(
              child: const Text('JSON (respaldo)'),
              onPressed: () => Navigator.pop(context, HistoryExportOption.json),
            ),
          ],
        );
      },
    );
  }

  Future<bool> confirmDeleteSession(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) {
            return AlertDialog(
              title: const Text('Eliminar sesión'),
              content: const Text(
                'Se hará un respaldo antes de borrar.\n¿Continuar?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Eliminar'),
                ),
              ],
            );
          },
        ) ==
        true;
  }

  Future<File?> chooseBackupFile(
    BuildContext context,
    List<File> backups,
  ) async {
    return await showDialog<File>(
      context: context,
      builder: (_) {
        return SimpleDialog(
          title: const Text('Seleccionar backup'),
          children: backups.map((file) {
            final name = file.path.split('/').last;
            return SimpleDialogOption(
              child: Text(name),
              onPressed: () => Navigator.pop(context, file),
            );
          }).toList(),
        );
      },
    );
  }

  Future<bool> confirmRestoreBackup(
    BuildContext context,
    String backupName,
  ) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) {
            return AlertDialog(
              title: const Text('Restaurar backup'),
              content: Text(
                'Se restaurará:\n\n$backupName\n\nLa base actual será reemplazada.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Restaurar'),
                ),
              ],
            );
          },
        ) ==
        true;
  }

  Future<bool> confirmPortableRestoreBackup(
    BuildContext context,
    String backupName, {
    required int schemaVersion,
    required bool requiresUpgrade,
    required int fileSizeBytes,
  }) async {
    final details = <String>[
      backupName,
      'Version de esquema: $schemaVersion',
      'Tamano: ${_formatBytes(fileSizeBytes)}',
      if (requiresUpgrade)
        'Se actualizaran las tablas al abrirlo en esta version de TA.',
    ].join('\n');

    return await showDialog<bool>(
          context: context,
          builder: (_) {
            return AlertDialog(
              title: const Text('Restaurar backup'),
              content: Text(
                'Se restaurara:\n\n$details\n\nLa base actual sera reemplazada.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Restaurar'),
                ),
              ],
            );
          },
        ) ==
        true;
  }

  Future<BackupDeliveryOption?> chooseBackupDelivery(
    BuildContext context,
  ) async {
    return await showDialog<BackupDeliveryOption>(
      context: context,
      builder: (_) {
        return SimpleDialog(
          title: const Text('Respaldo creado'),
          children: [
            SimpleDialogOption(
              child: const Text('Guardar archivo'),
              onPressed: () =>
                  Navigator.pop(context, BackupDeliveryOption.save),
            ),
            SimpleDialogOption(
              child: const Text('Compartir archivo'),
              onPressed: () =>
                  Navigator.pop(context, BackupDeliveryOption.share),
            ),
          ],
        );
      },
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}
