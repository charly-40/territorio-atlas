import 'dart:io';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:permission_handler/permission_handler.dart';

class BackupHelper {

  static Future<File> backupDatabase() async {

    // ====== VERIFICAR PERMISO REAL ======
    if (!await Permission.manageExternalStorage.isGranted) {

      final result = await Permission.manageExternalStorage.request();

      if (!result.isGranted) {
        throw Exception('Permiso de almacenamiento no concedido');
      }
    }

    final dbPath = await getDatabasesPath();
    final source = File(join(dbPath, 'atlas.db'));

    if (!await source.exists()) {
      throw Exception('DB no encontrada');
    }

    final dir = Directory('/storage/emulated/0/TerritorioAtlas/backups');

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final now = DateTime.now();

    final name =
        'atlas_${now.year}-${_d(now.month)}-${_d(now.day)}_'
        '${_d(now.hour)}-${_d(now.minute)}.db';

    final dest = File('${dir.path}/$name');

    return source.copy(dest.path);
  }

  static String _d(int n) {
    return n.toString().padLeft(2, '0');
  }
}