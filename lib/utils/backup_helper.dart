import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../services/portable_backup_service.dart';

class BackupHelper {
  static final PortableBackupService _service = PortableBackupService();

  static Future<PortableBackupFile> createPortableBackup() async {
    return _service.createTemporaryBackup();
  }

  static Future<String?> savePortableBackup(PortableBackupFile backup) async {
    final bytes = Uint8List.fromList(await backup.file.readAsBytes());
    return FilePicker.platform.saveFile(
      dialogTitle: 'Guardar respaldo de Territorio Atlas',
      fileName: backup.suggestedName,
      type: FileType.custom,
      allowedExtensions: ['db'],
      bytes: bytes,
    );
  }

  static Future<void> sharePortableBackup(PortableBackupFile backup) async {
    await Share.shareXFiles([
      XFile(backup.file.path, name: backup.suggestedName),
    ], text: 'Respaldo completo de Territorio Atlas');
  }

  static Future<File> backupDatabase() async {
    // ====== VERIFICAR PERMISO REAL ======
    if (!await Permission.manageExternalStorage.isGranted) {
      final result = await Permission.manageExternalStorage.request();

      if (!result.isGranted) {
        throw Exception('Permiso de almacenamiento no concedido');
      }
    }

    final dir = Directory('/storage/emulated/0/TerritorioAtlas/backups');

    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final backup = await createPortableBackup();
    final dest = File(join(dir.path, backup.suggestedName));

    try {
      final saved = await backup.file.copy(dest.path);
      await _service.validateBackupFile(
        saved,
        requireCurrentSchemaTables: true,
      );
      return saved;
    } finally {
      if (await backup.file.exists()) {
        await backup.file.delete();
      }
    }
  }
}
