import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class CommercialCatalogDocuments {
  final Object? productsDocument;
  final Object? profilesDocument;

  const CommercialCatalogDocuments({
    required this.productsDocument,
    required this.profilesDocument,
  });
}

class CommercialDataProvider {
  static const catalogUrl =
      'https://raw.githubusercontent.com/'
      'charly-40/elrefri-catalogo/refs/heads/main/'
      'catalogo_nuevo.json';

  static const profilesUrl =
      'https://raw.githubusercontent.com/'
      'charly-40/elrefri-catalogo/refs/heads/main/'
      'perfiles_comerciales.json';

  static const _catalogCacheFile = 'commercial_catalogo_nuevo_cache.json';
  static const _profilesCacheFile = 'commercial_perfiles_cache.json';
  static const _catalogAssetPath = 'assets/catalogo.json';
  static const _profilesAssetPath = 'assets/perfiles_comerciales.json';
  static const _networkTimeout = Duration(seconds: 8);

  const CommercialDataProvider();

  Future<CommercialCatalogDocuments> loadDocuments() async {
    final productsDocument = await _loadJsonDocument(
      remoteUri: Uri.parse(catalogUrl),
      cacheFileName: _catalogCacheFile,
      assetPath: _catalogAssetPath,
    );
    final profilesDocument = await _loadJsonDocument(
      remoteUri: Uri.parse(profilesUrl),
      cacheFileName: _profilesCacheFile,
      assetPath: _profilesAssetPath,
    );

    return CommercialCatalogDocuments(
      productsDocument: productsDocument,
      profilesDocument: profilesDocument,
    );
  }

  Future<Object?> _loadJsonDocument({
    required Uri remoteUri,
    required String cacheFileName,
    required String assetPath,
  }) async {
    final remoteDocument = await _readRemote(remoteUri);

    if (remoteDocument != null) {
      await _saveCache(cacheFileName, remoteDocument);
      return jsonDecode(remoteDocument);
    }

    final cachedDocument = await _readCache(cacheFileName);

    if (cachedDocument != null) {
      return jsonDecode(cachedDocument);
    }

    final assetDocument = await rootBundle.loadString(assetPath);
    return jsonDecode(assetDocument);
  }

  Future<String?> _readRemote(Uri uri) async {
    try {
      final response = await http.get(uri).timeout(_networkTimeout);

      if (response.statusCode == 200) {
        return response.body;
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  Future<void> _saveCache(String fileName, String content) async {
    try {
      final file = await _cacheFile(fileName);
      await file.writeAsString(content);
    } catch (_) {
      return;
    }
  }

  Future<String?> _readCache(String fileName) async {
    try {
      final file = await _cacheFile(fileName);

      if (!await file.exists()) {
        return null;
      }

      return file.readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<File> _cacheFile(String fileName) async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/$fileName');
  }
}
