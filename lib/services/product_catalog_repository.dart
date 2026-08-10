import 'dart:convert';

import 'dart:io';

import 'package:path_provider/path_provider.dart';

class ProductCatalogRepository {
  static const _fileName = 'catalogo_cache.json';

  static Map<int, dynamic>? _cache;

  static Future<Map<int, dynamic>> loadCatalog() async {
    if (_cache != null) {
      return _cache!;
    }

    final dir = await getApplicationDocumentsDirectory();

    final file = File('${dir.path}/$_fileName');

    if (!await file.exists()) {
      return {};
    }

    final jsonString = await file.readAsString();

    final decoded = jsonDecode(jsonString);

    final products = decoded['productos'] as List<dynamic>;

    final map = <int, dynamic>{};

    for (final product in products) {
      final item = product as Map<String, dynamic>;

      final id = item['id'] as int;

      map[id] = item;
    }

    _cache = map;

    return map;
  }
}
