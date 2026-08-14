import 'dart:io';
import 'package:file_picker/file_picker.dart';
import '../services/portable_backup_service.dart';

class RestoreHelper {
  static final PortableBackupService _service = PortableBackupService();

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
    await _service.restoreValidatedBackup(backupFile);
  }

  static Future<File?> pickBackupFile() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Seleccionar respaldo de Territorio Atlas',
      type: FileType.custom,
      allowedExtensions: ['db'],
      allowMultiple: false,
    );

    final path = result?.files.single.path;
    if (path == null) return null;
    return File(path);
  }

  static Future<BackupValidationResult> validateBackupFile(File backupFile) {
    return _service.validateBackupFile(backupFile);
  }
}
