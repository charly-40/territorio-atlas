import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'tile_math_service.dart';

class TileDownloadService {
  static const String baseUrl = "https://tile.openstreetmap.org";

  /// Obtiene el directorio donde se guardarán los tiles
  static Future<Directory> _getTileDirectory() async {
    final dir = await getApplicationDocumentsDirectory();

    final tileDir = Directory("${dir.path}/offline_tiles");

    if (!await tileDir.exists()) {
      await tileDir.create(recursive: true);
    }

    return tileDir;
  }

  /// Verifica si un tile ya existe
  static Future<bool> tileExists(AtlasTile tile) async {
    final dir = await _getTileDirectory();

    final file = File("${dir.path}/${tile.z}/${tile.x}/${tile.y}.png");

    return file.exists();
  }

  /// Descarga un tile individual
  static Future<void> downloadTile(AtlasTile tile) async {
    final dir = await getApplicationDocumentsDirectory();

    final path = "${dir.path}/offline_tiles/${tile.z}/${tile.x}/${tile.y}.png";

    final file = File(path);

    /// ✔ si ya existe no descargar
    if (await file.exists()) {
      return;
    }

    /// crear carpetas necesarias
    await file.parent.create(recursive: true);

    final url =
        "https://tile.openstreetmap.org/${tile.z}/${tile.x}/${tile.y}.png";

    final response = await http.get(Uri.parse(url));

    if (response.statusCode == 200) {
      await file.writeAsBytes(response.bodyBytes);
    }
  }

  static Future<Set<String>> getExistingTiles() async {
    final dir = await _getTileDirectory();

    final tiles = <String>{};

    if (!await dir.exists()) return tiles;

    await for (final entity in dir.list(recursive: true)) {
      if (entity is File && entity.path.endsWith(".png")) {
        tiles.add(entity.path);
      }
    }

    return tiles;
  }
}
