import 'dart:io';

class ErpFileInfo {
  final String filePath;
  final String fileName;
  final String day;
  final String cedis;
  final String route;
  final String seller;

  ErpFileInfo({
    required this.filePath,
    required this.fileName,
    required this.day,
    required this.cedis,
    required this.route,
    required this.seller,
  });
}

class ErpScanner {
  static const String erpFolder = "/storage/emulated/0/froid/backup/";

  static Future<List<ErpFileInfo>> scan() async {
    final dir = Directory(erpFolder);

    if (!await dir.exists()) {
      return [];
    }

    final files = dir.listSync();

    List<ErpFileInfo> result = [];

    for (final entity in files) {
      if (entity is! File) continue;

      final name = entity.path.split('/').last;

      if (!name.toLowerCase().endsWith(".db.zip")) continue;

      final parsed = _parseFileName(name);

      if (parsed == null) continue;

      result.add(
        ErpFileInfo(
          filePath: entity.path,
          fileName: name,
          day: parsed['day']!,
          cedis: parsed['cedis']!,
          route: parsed['route']!,
          seller: parsed['seller']!,
        ),
      );
    }

    result.sort((a, b) => b.fileName.compareTo(a.fileName));

    return result;
  }

  static Map<String, String>? _parseFileName(String name) {
    try {
      final parts = name.split('_');

      if (parts.length < 3) return null;

      final day = parts[0];

      final code = parts[2];

      if (code.length < 8) return null;

      final cedis = code.substring(0, 3);
      final route = code.substring(3, 6);
      final seller = code.substring(6, 8);

      return {"day": day, "cedis": cedis, "route": route, "seller": seller};
    } catch (_) {
      return null;
    }
  }
}
