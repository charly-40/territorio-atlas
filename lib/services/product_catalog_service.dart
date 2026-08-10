import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class ProductCatalogService {
  static const _logName = 'ProductCatalogService';
  static const _networkTimeout = Duration(seconds: 8);

  static const _catalogUrl =
      'https://raw.githubusercontent.com/'
      'charly-40/elrefri-catalogo/main/'
      'catalogo_nuevo.json';

  static const _promotionsUrl =
      'https://raw.githubusercontent.com/'
      'charly-40/elrefri-catalogo/main/'
      'promociones.json';

  Future<List<dynamic>> loadCatalog() async {
    try {
      _log(
        'loadCatalog start file=product_catalog_service.dart url=$_catalogUrl',
      );

      final response = await http
          .get(Uri.parse(_catalogUrl))
          .timeout(_networkTimeout);

      _log(
        'catalog remote response file=product_catalog_service.dart '
        'statusCode=${response.statusCode} bodyLength=${response.body.length}',
      );

      if (response.statusCode == 200) {
        final directory = await getApplicationDocumentsDirectory();

        final file = File('${directory.path}/catalogo_cache.json');

        try {
          await file.writeAsString(response.body);
        } catch (error, stackTrace) {
          _logError(
            'catalog cache save failed but remote parse will continue '
            'file=product_catalog_service.dart',
            error,
            stackTrace,
          );
        }

        final catalog = _decodeCatalog(response.body);

        _log(
          'catalog loaded from remote file=product_catalog_service.dart '
          'items=${catalog.length}',
        );

        return catalog;
      }
    } catch (error, stackTrace) {
      _logError(
        'loadCatalog remote failed file=product_catalog_service.dart',
        error,
        stackTrace,
      );
    }

    return _loadLocalCatalog();
  }

  Future<List<dynamic>> _loadLocalCatalog() async {
    final directory = await getApplicationDocumentsDirectory();

    final file = File('${directory.path}/catalogo_cache.json');

    if (!await file.exists()) {
      _log('local catalog missing file=product_catalog_service.dart');

      return [];
    }

    final content = await file.readAsString();

    final catalog = _decodeCatalog(content);

    _log(
      'catalog loaded from cache file=product_catalog_service.dart '
      'path=${file.path} items=${catalog.length}',
    );

    return catalog;
  }

  Future<List<dynamic>> loadPromotions() async {
    try {
      _log(
        'loadPromotions start file=product_catalog_service.dart '
        'url=$_promotionsUrl',
      );

      final response = await http
          .get(Uri.parse(_promotionsUrl))
          .timeout(_networkTimeout);

      _log(
        'promotions remote response file=product_catalog_service.dart '
        'statusCode=${response.statusCode} bodyLength=${response.body.length}',
      );

      if (response.statusCode == 200) {
        final directory = await getApplicationDocumentsDirectory();

        final file = File('${directory.path}/promotions_cache.json');

        try {
          await file.writeAsString(response.body);
        } catch (error, stackTrace) {
          _logError(
            'promotions cache save failed but remote parse will continue '
            'file=product_catalog_service.dart',
            error,
            stackTrace,
          );
        }

        final promotions = jsonDecode(_stripJsonComments(response.body));

        _log(
          'promotions loaded file=product_catalog_service.dart '
          'type=${promotions.runtimeType}',
        );

        return promotions;
      }
    } catch (error, stackTrace) {
      _logError(
        'loadPromotions failed file=product_catalog_service.dart',
        error,
        stackTrace,
      );
    }

    return _loadLocalPromotions();
  }

  Future<List<dynamic>> _loadLocalPromotions() async {
    final directory = await getApplicationDocumentsDirectory();

    final file = File('${directory.path}/promotions_cache.json');

    if (!await file.exists()) {
      _log('local promotions missing file=product_catalog_service.dart');

      return [];
    }

    final content = await file.readAsString();

    final promotions = jsonDecode(_stripJsonComments(content));

    _log(
      'promotions loaded from cache file=product_catalog_service.dart '
      'path=${file.path} type=${promotions.runtimeType}',
    );

    return promotions;
  }

  Future<Map<int, dynamic>> loadCatalogMap() async {
    final catalog = await loadCatalog();

    final map = <int, dynamic>{};

    for (final item in catalog) {
      final product = item as Map<String, dynamic>;

      final rawId = product['id_producto'] ?? product['id'];
      final id = rawId is int ? rawId : int.tryParse(rawId.toString());

      if (id == null) {
        _log(
          'catalog item skipped invalid id file=product_catalog_service.dart '
          'rawId=$rawId product=$product',
        );

        continue;
      }

      map[id] = product;
    }

    _log(
      'catalog map built file=product_catalog_service.dart '
      'catalog keys count=${map.keys.length} '
      'contains6432=${map.containsKey(6432)} '
      'contains6832=${map.containsKey(6832)} '
      'contains6382=${map.containsKey(6382)}',
    );

    return map;
  }

  List<dynamic> _decodeCatalog(String jsonString) {
    final decoded = jsonDecode(jsonString);

    if (decoded is List<dynamic>) {
      return decoded;
    }

    if (decoded is Map<String, dynamic>) {
      final products = decoded['productos'];

      if (products is List<dynamic>) {
        return products;
      }
    }

    throw FormatException(
      'Formato de catalogo no soportado: ${decoded.runtimeType}',
    );
  }

  String _stripJsonComments(String jsonString) {
    return jsonString.replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
  }

  static void _log(String message) {
    developer.log(message, name: _logName);
  }

  static void _logError(String message, Object error, StackTrace stackTrace) {
    developer.log(
      message,
      name: _logName,
      error: error,
      stackTrace: stackTrace,
    );
  }
}
