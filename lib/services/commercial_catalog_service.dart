import 'commercial_data_provider.dart';

class CommercialCatalogService {
  CommercialCatalogService._();

  static final CommercialCatalogService instance = CommercialCatalogService._();

  final Map<int, CommercialCatalogProduct> _productsById = {};
  final Map<int, CommercialMasterProduct> _masterProductsById = {};
  final Map<int, CommercialCatalogProfile> _profilesByProductId = {};
  final Map<String, CommercialCatalogProfile> _profilesByKey = {};
  final Map<String, CommercialCatalogProfile> _profilesByBrandPresentation = {};
  final Map<String, CommercialCatalogProfile> _profilesByBrand = {};
  final Set<String> _wholeUnitPresentations = {};
  final List<CommercialCatalogProfile> _profiles = [];

  bool _initialized = false;

  bool get isInitialized => _initialized;

  List<CommercialCatalogProduct> get products {
    return List<CommercialCatalogProduct>.unmodifiable(_productsById.values);
  }

  Future<void> initialize({
    CommercialDataProvider dataProvider = const CommercialDataProvider(),
  }) async {
    if (_initialized) {
      return;
    }

    final documents = await dataProvider.loadDocuments();

    _loadProfiles(_profilesPayload(documents.profilesDocument));
    _loadProducts(_productsPayload(documents.productsDocument));

    _buildMasterProducts();
    _assignProfiles();

    _initialized = true;
  }

  CommercialCatalogProduct? getProduct(int productId) {
    return _productsById[productId];
  }

  CommercialMasterProduct? getMasterProduct(int productId) {
    final product = getProduct(productId);
    final masterId = product?.masterId ?? product?.productId;

    if (masterId == null) {
      return null;
    }

    return _masterProductsById[masterId];
  }

  CommercialCatalogProfile? getCommercialProfile(int productId) {
    return _profilesByProductId[productId];
  }

  double? getPiecesPerBox(int productId) {
    return getProduct(productId)?.piecesPerBox;
  }

  double? getPricePerBox(int productId) {
    return getProduct(productId)?.pricePerBox;
  }

  double? getPricePerPiece(int productId) {
    final product = getProduct(productId);

    if (product == null || product.piecesPerBox <= 0) {
      return null;
    }

    return product.pricePerBox / product.piecesPerBox;
  }

  double? getPublicPrice(int productId) {
    return getProduct(productId)?.publicPrice;
  }

  String? getPromotionGroup(int productId) {
    return getProduct(productId)?.promotionGroup;
  }

  int? getCommercialOrder(int productId) {
    return getProduct(productId)?.commercialOrder;
  }

  String? getBrand(int productId) {
    return getProduct(productId)?.brand;
  }

  String? getPresentation(int productId) {
    return getProduct(productId)?.presentation;
  }

  List<String> get mixedBrands {
    final values = <String>{};

    for (final profile in _profiles) {
      values.addAll(profile.mixBrands);

      if (profile.permiteSurtido) {
        values.addAll(profile.brands);
      }
    }

    return List<String>.unmodifiable(values);
  }

  bool isMixedBrand(String brand) {
    final normalizedBrand = _normalizeLookupValue(brand);

    if (normalizedBrand.isEmpty) {
      return false;
    }

    return _profiles.any((profile) {
      if (!profile.permiteSurtido) {
        return false;
      }

      return profile.matchesBrand(normalizedBrand);
    });
  }

  bool isLargePresentation(String presentation) {
    final normalizedPresentation = _normalizeLookupValue(presentation);

    if (normalizedPresentation.isEmpty) {
      return false;
    }

    return _wholeUnitPresentations.contains(normalizedPresentation);
  }

  CommercialCatalogProfile getProfileFor({
    required String brand,
    required String presentation,
  }) {
    final normalizedBrand = _normalizeLookupValue(brand);
    final normalizedPresentation = _normalizeLookupValue(presentation);
    final directProfile =
        _profilesByBrandPresentation[_profileLookupKey(
          normalizedBrand,
          normalizedPresentation,
        )];

    if (directProfile != null) {
      return directProfile;
    }

    final matchingProfiles = _profiles.where((profile) {
      return profile.matches(
        brand: normalizedBrand,
        presentation: normalizedPresentation,
      );
    }).toList()..sort((a, b) => b.priority.compareTo(a.priority));

    if (matchingProfiles.isNotEmpty) {
      return matchingProfiles.first;
    }

    final brandProfile = _profilesByBrand[normalizedBrand];

    if (brandProfile != null) {
      return brandProfile;
    }

    return _defaultProfile;
  }

  String commercialFamily({
    required String brand,
    required String presentation,
  }) {
    final profile = getProfileFor(brand: brand, presentation: presentation);
    final normalizedPresentation = _normalizeOutputValue(presentation);
    final normalizedBrand = _normalizeOutputValue(brand);

    if (profile.permiteSurtido && profile.commercialFamilyPrefix.isNotEmpty) {
      return '${profile.commercialFamilyPrefix}_$normalizedPresentation';
    }

    return '${normalizedBrand}_$normalizedPresentation';
  }

  String opportunityGroup({
    required String brand,
    required String presentation,
  }) {
    final profile = getProfileFor(brand: brand, presentation: presentation);
    final normalizedPresentation = _normalizeOutputValue(presentation);
    final normalizedBrand = _normalizeOutputValue(brand);

    if (profile.permiteSurtido && profile.opportunityGroupLabel.isNotEmpty) {
      return '${profile.opportunityGroupLabel} $normalizedPresentation';
    }

    return '$normalizedBrand $normalizedPresentation';
  }

  double normalizeQuantity({
    required String brand,
    required String presentation,
    required double quantity,
  }) {
    final profile = getProfileFor(brand: brand, presentation: presentation);
    final quantityPieces = quantity * profile.unidadVentaPiezas;
    final normalizedPieces = normalizePieces(
      brand: brand,
      presentation: presentation,
      quantityPieces: quantityPieces,
    );

    if (profile.unidadVentaPiezas <= 0) {
      return normalizedPieces;
    }

    return normalizedPieces / profile.unidadVentaPiezas;
  }

  double normalizePieces({
    required String brand,
    required String presentation,
    required double quantityPieces,
  }) {
    final profile = getProfileFor(brand: brand, presentation: presentation);
    final increment = profile.effectiveIncrementoPiezas;

    if (increment <= 0) {
      return quantityPieces;
    }

    return ((quantityPieces / increment).round() * increment).toDouble();
  }

  bool isValidCapturePieces({
    required String brand,
    required String presentation,
    required double quantityPieces,
  }) {
    final profile = getProfileFor(brand: brand, presentation: presentation);

    if (quantityPieces < profile.capturaMinimaPiezas) {
      return false;
    }

    final increment = profile.effectiveIncrementoPiezas;

    if (increment <= 0) {
      return true;
    }

    return quantityPieces % increment == 0;
  }

  String dominantFamily({
    required int productId,
    required String brand,
    required String presentation,
  }) {
    final product = getProduct(productId);
    final productProfile = product == null ? null : _resolveProfile(product);
    final profile =
        productProfile ??
        getProfileFor(brand: brand, presentation: presentation);
    final profileFamily = _familyFromProfileKey(profile.key);

    if (profileFamily.isNotEmpty && profile.key != _defaultProfile.key) {
      return profileFamily;
    }

    return brand.toLowerCase();
  }

  void _loadProfiles(Object? rawProfiles) {
    final profiles = _asList(rawProfiles);

    for (final item in profiles) {
      if (item is! Map) {
        continue;
      }

      final profile = CommercialCatalogProfile.fromJson(
        Map<String, dynamic>.from(item),
      );

      if (profile.key.isNotEmpty) {
        _profilesByKey[profile.key] = profile;
        _profilesByKey[_normalizeKey(profile.key)] = profile;
        _profiles.add(profile);

        if (!profile.ventaFraccionada) {
          _wholeUnitPresentations.addAll(profile.presentations);
        }
      }
    }
  }

  void _loadProducts(Object? rawProducts) {
    final products = _asList(rawProducts);

    for (final item in products) {
      if (item is! Map) {
        continue;
      }

      final product = CommercialCatalogProduct.fromJson(
        Map<String, dynamic>.from(item),
      );

      _productsById[product.productId] = product;
    }
  }

  void _buildMasterProducts() {
    final grouped = <int, List<CommercialCatalogProduct>>{};

    for (final product in _productsById.values) {
      final masterId = product.masterId ?? product.productId;
      grouped.putIfAbsent(masterId, () => []).add(product);
    }

    grouped.forEach((masterId, products) {
      _masterProductsById[masterId] = CommercialMasterProduct(
        masterId: masterId,
        products: List<CommercialCatalogProduct>.unmodifiable(products),
      );
    });
  }

  void _assignProfiles() {
    for (final product in _productsById.values) {
      final profile = _resolveProfile(product);

      if (profile != null) {
        _profilesByProductId[product.productId] = profile;
        _indexProfileForProduct(product, profile);
      }
    }
  }

  CommercialCatalogProfile? _resolveProfile(CommercialCatalogProduct product) {
    for (final key in [
      product.commercialProfileKey,
      product.promotionGroup,
      product.commercialFamily,
      product.family,
      product.brand,
    ]) {
      final normalized = _normalizeKey(key);
      final profile = _profilesByKey[normalized] ?? _profilesByKey[key];

      if (profile != null) {
        return profile;
      }
    }

    return null;
  }

  void _indexProfileForProduct(
    CommercialCatalogProduct product,
    CommercialCatalogProfile profile,
  ) {
    final normalizedBrand = _normalizeLookupValue(product.brand);
    final normalizedPresentation = _normalizeLookupValue(product.presentation);

    if (normalizedBrand.isNotEmpty) {
      _profilesByBrand.putIfAbsent(normalizedBrand, () => profile);
    }

    if (normalizedBrand.isNotEmpty && normalizedPresentation.isNotEmpty) {
      _profilesByBrandPresentation.putIfAbsent(
        _profileLookupKey(normalizedBrand, normalizedPresentation),
        () => profile,
      );
    }

    if (!profile.ventaFraccionada && normalizedPresentation.isNotEmpty) {
      _wholeUnitPresentations.add(normalizedPresentation);
    }
  }

  static Object? _productsPayload(Object? decoded) {
    if (decoded is Map<String, dynamic>) {
      return decoded['productos'];
    }

    return decoded;
  }

  static Object? _profilesPayload(Object? decoded) {
    if (decoded is Map<String, dynamic>) {
      return decoded['perfiles_comerciales'];
    }

    return decoded;
  }

  static List<dynamic> _asList(Object? value) {
    if (value is List<dynamic>) {
      return value;
    }

    return const [];
  }

  static String _normalizeKey(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
  }

  static String _normalizeLookupValue(String value) {
    return value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9.]+'), '').trim();
  }

  static String _normalizeOutputValue(String value) {
    return value.toUpperCase().trim();
  }

  static String _profileLookupKey(String brand, String presentation) {
    return '$brand|$presentation';
  }

  static String _familyFromProfileKey(String key) {
    final normalized = key.trim();

    if (normalized.isEmpty) {
      return '';
    }

    return normalized.split('_').first.toLowerCase();
  }

  static const _defaultProfile = CommercialCatalogProfile(
    key: 'default',
    permiteSurtido: false,
    mostrarSabores: true,
    modoCaptura: 'producto',
    ventaFraccionada: true,
    capturaMinimaPiezas: 1,
    incrementoPiezas: 1,
    unidadVentaPiezas: 1,
    mixBrands: [],
    brands: [],
    presentations: [],
    commercialFamilyPrefix: '',
    opportunityGroupLabel: '',
    priority: 0,
  );
}

class CommercialCatalogProduct {
  final int productId;
  final int? masterId;
  final String name;
  final String masterName;
  final String brand;
  final String presentation;
  final String family;
  final String commercialFamily;
  final String commercialProfileKey;
  final String promotionGroup;
  final int? commercialOrder;
  final double piecesPerBox;
  final double pricePerBox;
  final double publicPrice;

  const CommercialCatalogProduct({
    required this.productId,
    required this.masterId,
    required this.name,
    required this.masterName,
    required this.brand,
    required this.presentation,
    required this.family,
    required this.commercialFamily,
    required this.commercialProfileKey,
    required this.promotionGroup,
    required this.commercialOrder,
    required this.piecesPerBox,
    required this.pricePerBox,
    required this.publicPrice,
  });

  factory CommercialCatalogProduct.fromJson(Map<String, dynamic> json) {
    return CommercialCatalogProduct(
      productId: _requiredInt(json['id_producto'] ?? json['id']),
      masterId: _intValue(json['id_maestro']),
      name: _firstText([json['nombre_catalogo'], json['nombre'], json['name']]),
      masterName: _firstText([
        json['nombre_maestro'],
        json['producto_maestro'],
      ]),
      brand: _text(json['marca'] ?? json['brand']),
      presentation: _text(json['presentacion'] ?? json['presentation']),
      family: _firstText([
        json['nombre_familia'],
        json['familia'],
        json['categoria'],
        json['category'],
      ]),
      commercialFamily: _firstText([
        json['familia_comercial'],
        json['commercial_family'],
        json['grupo_comercial'],
      ]),
      commercialProfileKey: _firstText([
        json['perfil_comercial'],
        json['commercial_profile'],
        json['perfil'],
      ]),
      promotionGroup: _firstText([
        json['grupo_promocion'],
        json['promotion_group'],
        json['id_promocion'],
      ]),
      commercialOrder: _intValue(
        json['orden_comercial'] ??
            json['orden_catalogo'] ??
            json['orden'] ??
            json['displayOrder'] ??
            json['display_order'],
      ),
      piecesPerBox: _numberValue(json['piezas_caja'], fallback: 1),
      pricePerBox: _numberValue(json['precio_caja']),
      publicPrice: _numberValue(
        json['precio_al_publico'] ??
            json['precio_publico'] ??
            json['precio_reventa'],
      ),
    );
  }

  static int _requiredInt(Object? value) {
    final parsed = _intValue(value);

    if (parsed == null) {
      throw FormatException('Producto sin id valido: $value');
    }

    return parsed;
  }

  static int? _intValue(Object? value) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '');
  }

  static double _numberValue(Object? value, {double fallback = 0}) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static String _firstText(List<Object?> values) {
    for (final value in values) {
      final text = _text(value);

      if (text.isNotEmpty) {
        return text;
      }
    }

    return '';
  }

  static String _text(Object? value) {
    return value?.toString().trim() ?? '';
  }
}

class CommercialMasterProduct {
  final int masterId;
  final List<CommercialCatalogProduct> products;

  const CommercialMasterProduct({
    required this.masterId,
    required this.products,
  });

  CommercialCatalogProduct? get representativeProduct {
    if (products.isEmpty) {
      return null;
    }

    return products.first;
  }
}

class CommercialCatalogProfile {
  final String key;
  final bool permiteSurtido;
  final bool mostrarSabores;
  final String modoCaptura;
  final bool ventaFraccionada;
  final int capturaMinimaPiezas;
  final int incrementoPiezas;
  final int unidadVentaPiezas;
  final List<String> mixBrands;
  final List<String> brands;
  final List<String> presentations;
  final String commercialFamilyPrefix;
  final String opportunityGroupLabel;
  final int priority;

  const CommercialCatalogProfile({
    required this.key,
    required this.permiteSurtido,
    required this.mostrarSabores,
    required this.modoCaptura,
    required this.ventaFraccionada,
    required this.capturaMinimaPiezas,
    required this.incrementoPiezas,
    required this.unidadVentaPiezas,
    required this.mixBrands,
    required this.brands,
    required this.presentations,
    required this.commercialFamilyPrefix,
    required this.opportunityGroupLabel,
    required this.priority,
  });

  factory CommercialCatalogProfile.fromJson(Map<String, dynamic> json) {
    final key = _profileKey(json);
    final keyParts = _profileKeyParts(key);

    return CommercialCatalogProfile(
      key: key,
      permiteSurtido: _boolValue(json['permite_surtido']),
      mostrarSabores: _boolValue(json['mostrar_sabores']),
      modoCaptura: _textValue(json['modo_captura'], fallback: 'producto'),
      ventaFraccionada: _boolValue(json['venta_fraccionada']),
      capturaMinimaPiezas: _intValue(json['captura_minima_piezas']) ?? 1,
      incrementoPiezas: _intValue(json['incremento_piezas']) ?? 1,
      unidadVentaPiezas: _intValue(json['unidad_venta_piezas']) ?? 1,
      mixBrands: _normalizedStringList(json['mezcla_marcas']),
      brands: _profileBrands(json, keyParts),
      presentations: _normalizedStringList(
        json['presentations'] ??
            json['presentaciones'] ??
            keyParts.presentation,
      ),
      commercialFamilyPrefix:
          (json['commercialFamilyPrefix'] ??
                  json['commercial_family_prefix'] ??
                  '')
              .toString()
              .trim(),
      opportunityGroupLabel:
          (json['opportunityGroupLabel'] ??
                  json['opportunity_group_label'] ??
                  '')
              .toString()
              .trim(),
      priority: _intValue(json['priority'] ?? json['prioridad']) ?? 0,
    );
  }

  int get effectiveIncrementoPiezas {
    if (!ventaFraccionada) {
      return unidadVentaPiezas;
    }

    return incrementoPiezas;
  }

  List<String> get mezclaMarcas {
    return mixBrands;
  }

  bool matches({required String brand, required String presentation}) {
    final brandMatches = brands.isEmpty || matchesBrand(brand);
    final presentationMatches =
        presentations.isEmpty || matchesPresentation(presentation);

    return brandMatches && presentationMatches;
  }

  bool matchesBrand(String brand) {
    return brands.contains(brand) || mixBrands.contains(brand);
  }

  bool matchesPresentation(String presentation) {
    return presentations.contains(presentation);
  }

  static String _profileKey(Map<String, dynamic> json) {
    final value = json['key'] ?? json['id'] ?? json['perfil'] ?? json['nombre'];

    return value?.toString().trim() ?? '';
  }

  static _ProfileKeyParts _profileKeyParts(String key) {
    final parts = key.split('_');

    if (parts.length < 2) {
      return _ProfileKeyParts(brand: key, presentation: '');
    }

    return _ProfileKeyParts(
      brand: parts.first,
      presentation: parts.sublist(1).join('_'),
    );
  }

  static List<String> _profileBrands(
    Map<String, dynamic> json,
    _ProfileKeyParts keyParts,
  ) {
    final explicit = _normalizedStringList(json['brands'] ?? json['marcas']);

    if (explicit.isNotEmpty) {
      return explicit;
    }

    if (keyParts.brand.isEmpty) {
      return const [];
    }

    return [_normalizeLookupValue(keyParts.brand)];
  }

  static bool _boolValue(Object? value) {
    if (value is bool) {
      return value;
    }

    final normalized = value?.toString().trim().toLowerCase();

    return normalized == 'true' || normalized == '1' || normalized == 'si';
  }

  static int? _intValue(Object? value) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value?.toString() ?? '');
  }

  static String _textValue(Object? value, {required String fallback}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static List<String> _stringList(Object? value) {
    if (value is List) {
      return value.map((item) => item.toString()).toList(growable: false);
    }

    final text = value?.toString().trim() ?? '';

    if (text.isEmpty) {
      return const [];
    }

    return text
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }

  static List<String> _normalizedStringList(Object? value) {
    return _stringList(
      value,
    ).map(_normalizeLookupValue).toList(growable: false);
  }

  static String _normalizeLookupValue(String value) {
    return value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9.]+'), '').trim();
  }
}

class _ProfileKeyParts {
  final String brand;
  final String presentation;

  const _ProfileKeyParts({required this.brand, required this.presentation});
}
