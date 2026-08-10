import 'dart:io';

import 'dart:developer' as developer;

import 'package:http/http.dart' as http;

import 'package:path_provider/path_provider.dart';

import '../../models/promotions/combo_promotion.dart';
import '../../models/promotions/promotion.dart';

import '../promotion_parser.dart';

class PromotionRepository {
  static const _logName = 'PromotionRepository';
  static const _networkTimeout = Duration(seconds: 8);

  static const _url =
      'https://raw.githubusercontent.com/charly-40/elrefri-catalogo/refs/heads/main/promociones.json';

  static const _fileName = 'promociones_cache.json';

  static Future<List<Promotion>> loadPromotions() async {
    try {
      _log('loadPromotions start file=promotion_repository.dart url=$_url');

      final response = await http.get(Uri.parse(_url)).timeout(_networkTimeout);

      _log(
        'remote response file=promotion_repository.dart '
        'statusCode=${response.statusCode} bodyLength=${response.body.length}',
      );

      if (response.statusCode == 200) {
        final jsonString = response.body;

        try {
          await _saveCache(jsonString);
        } catch (error, stackTrace) {
          _logError(
            '_saveCache failed but remote parse will continue '
            'file=promotion_repository.dart',
            error,
            stackTrace,
          );
        }

        final promotions = PromotionParser.parse(jsonString);

        _logPromotionSummary(source: 'remote', promotions: promotions);

        return promotions;
      }
    } catch (error, stackTrace) {
      _logError(
        'loadPromotions remote failed file=promotion_repository.dart',
        error,
        stackTrace,
      );
    }

    final cache = await _readCache();

    if (cache != null) {
      final promotions = PromotionParser.parse(cache);

      _logPromotionSummary(source: 'cache', promotions: promotions);

      return promotions;
    }

    _log('loadPromotions returning empty file=promotion_repository.dart');

    return [];
  }

  static Future<void> _saveCache(String jsonString) async {
    final dir = await getApplicationDocumentsDirectory();

    final file = File('${dir.path}/$_fileName');

    await file.writeAsString(jsonString);

    _log(
      'cache saved file=promotion_repository.dart '
      'path=${file.path} length=${jsonString.length}',
    );
  }

  static Future<String?> _readCache() async {
    try {
      final dir = await getApplicationDocumentsDirectory();

      final file = File('${dir.path}/$_fileName');

      if (await file.exists()) {
        final cache = await file.readAsString();

        _log(
          'cache read file=promotion_repository.dart '
          'path=${file.path} length=${cache.length}',
        );

        return cache;
      }
    } catch (error, stackTrace) {
      _logError(
        '_readCache failed file=promotion_repository.dart',
        error,
        stackTrace,
      );
    }

    _log('cache missing file=promotion_repository.dart');

    return null;
  }

  static void _logPromotionSummary({
    required String source,
    required List<Promotion> promotions,
  }) {
    final comboPromotions = promotions.whereType<ComboPromotion>().toList();

    _log(
      'promotions loaded file=promotion_repository.dart source=$source '
      'promotions.length=${promotions.length} '
      'comboPromotions.length=${comboPromotions.length} '
      'comboIds=${comboPromotions.map((promo) => promo.id).toList()}',
    );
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
