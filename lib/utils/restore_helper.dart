import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../db/database_helper.dart';

class RestoreHelper {
  // ================= LISTAR BACKUPS =================

  static Future<List<File>> listBackups() async {
    final dir = Directory('/storage/emulated/0/TerritorioAtlas/backups');

    if (!await dir.exists()) {
      return [];
    }

    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.db'))
        .toList();

    // ordenar por nombre (los más recientes primero)
    files.sort((a, b) => b.path.compareTo(a.path));

    return files;
  }

  // ================= RESTAURAR BACKUP =================

  static Future<void> restoreFromFile(File backupFile) async {
    if (!await backupFile.exists()) {
      throw Exception("Backup no encontrado");
    }

    // 1 cerrar SQLite y limpiar singleton
    await DatabaseHelper.instance.resetDatabase();

    // 2 obtener ruta real de la DB
    final dbPath = await getDatabasesPath();

    final atlasPath = join(dbPath, 'atlas.db');

    final atlasFile = File(atlasPath);

    // 3 borrar base actual
    if (await atlasFile.exists()) {
      await atlasFile.delete();
    }

    // 4 copiar backup
    await backupFile.copy(atlasPath);
  }
}
