import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'tile_math_service.dart';

class TileDownloadService {
  static const String baseUrl = 'https://tile.openstreetmap.org';

  // Identificación de Territorio Atlas.
  static const Map<String, String> _headers = {
    'User-Agent': 'TerritorioAtlas/1.1.1 (contact: jcvv40@gmail.com)',
    'Referer': 'https://www.openstreetmap.org/',
    'Accept': 'image/png,image/*;q=0.9,*/*;q=0.8',
  };

  /// Obtiene el directorio donde se guardarán los tiles.
  static Future<Directory> _getTileDirectory() async {
    final dir = await getApplicationDocumentsDirectory();

    final tileDir = Directory('${dir.path}/offline_tiles');

    if (!await tileDir.exists()) {
      await tileDir.create(recursive: true);
    }

    return tileDir;
  }

  /// Verifica si un tile ya existe.
  static Future<bool> tileExists(AtlasTile tile) async {
    final dir = await _getTileDirectory();

    final file = File(
      '${dir.path}/${tile.z}/${tile.x}/${tile.y}.png',
    );

    return file.exists();
  }

  /// Descarga un tile individual.
  static Future<void> downloadTile(AtlasTile tile) async {
    final dir = await getApplicationDocumentsDirectory();

    final file = File(
      '${dir.path}/offline_tiles/${tile.z}/${tile.x}/${tile.y}.png',
    );

    // No descargar si ya existe.
    if (await file.exists()) {
      return;
    }

    await file.parent.create(recursive: true);

    final url = '$baseUrl/${tile.z}/${tile.x}/${tile.y}.png';

    final response = await http.get(
      Uri.parse(url),
      headers: _headers,
    );

    // No guardar respuestas HTTP incorrectas.
    if (response.statusCode != 200) {
      throw HttpException(
        'Error al descargar mosaico: HTTP ${response.statusCode}',
        uri: Uri.parse(url),
      );
    }

    // Verificar que sea una imagen PNG real.
    final bytes = response.bodyBytes;

    const pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

    if (bytes.length < 24) {
      throw const FormatException('El mosaico recibido está incompleto.');
    }

    for (var i = 0; i < pngSignature.length; i++) {
      if (bytes[i] != pngSignature[i]) {
        throw const FormatException(
          'La respuesta recibida no es un PNG válido.',
        );
      }
    }

    // Verificar dimensiones PNG distintas de cero.
    final width =
        (bytes[16] << 24) |
        (bytes[17] << 16) |
        (bytes[18] << 8) |
        bytes[19];

    final height =
        (bytes[20] << 24) |
        (bytes[21] << 16) |
        (bytes[22] << 8) |
        bytes[23];

    if (width == 0 || height == 0) {
      throw const FormatException(
        'El mosaico recibido tiene dimensiones inválidas.',
      );
    }

    await file.writeAsBytes(bytes);
  }

  static Future<Set<String>> getExistingTiles() async {
    final dir = await _getTileDirectory();

    final tiles = <String>{};

    if (!await dir.exists()) return tiles;

    await for (final entity in dir.list(recursive: true)) {
      if (entity is File &&
          entity.path.toLowerCase().endsWith('.png')) {
        tiles.add(entity.path);
      }
    }

    return tiles;
  }

  static Future<TileDeletionResult> deleteOfflineTiles() async {
    final dir = await getApplicationDocumentsDirectory();

    final tileDir = Directory('${dir.path}/offline_tiles');

    if (!await tileDir.exists()) {
      return const TileDeletionResult();
    }

    var deleted = 0;
    var failed = 0;

    await for (final entity in tileDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File ||
          !entity.path.toLowerCase().endsWith('.png')) {
        continue;
      }

      try {
        await entity.delete();
        deleted++;
      } on FileSystemException {
        failed++;
      }
    }

    return TileDeletionResult(
      deleted: deleted,
      failed: failed,
    );
  }
}

class TileDeletionResult {
  final int deleted;
  final int failed;

  const TileDeletionResult({
    this.deleted = 0,
    this.failed = 0,
  });
}