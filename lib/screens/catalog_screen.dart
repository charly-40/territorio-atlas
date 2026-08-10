import 'package:flutter/material.dart';

import '../services/product_catalog_service.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final service = ProductCatalogService();
  final searchController = TextEditingController();

  List<dynamic> products = [];
  List<_CatalogFamily> families = [];
  String query = '';
  String selectedBrand = '';
  String selectedFamily = '';

  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final result = await service.loadCatalog();

      if (!mounted) return;

      setState(() {
        products = result;
        families = _buildFamilies(result);
        loading = false;
      });
    } catch (error) {
      debugPrint('CatalogScreen.load error: $error');

      if (!mounted) return;

      setState(() {
        products = [];
        families = [];
        loading = false;
      });
    }
  }

  List<_CatalogFamily> _buildFamilies(List<dynamic> catalog) {
    final familiesByMasterId = <String, List<Map<String, dynamic>>>{};

    for (final item in catalog) {
      if (item is! Map) continue;

      final product = Map<String, dynamic>.from(item);
      final masterId = _text(product['id_maestro']);
      final productId = _text(product['id_producto'] ?? product['id']);
      final key = masterId.isNotEmpty ? masterId : productId;

      if (key.isEmpty) continue;

      familiesByMasterId.putIfAbsent(key, () => []).add(product);
    }

    return familiesByMasterId.entries.map((entry) {
      final skus = entry.value;
      final representative = _representativeProduct(skus);

      return _CatalogFamily(
        masterId: entry.key,
        title: _familyTitle(representative),
        brand: _text(representative['marca'] ?? representative['brand']),
        family: _familyFilterLabel(representative),
        imageUrl: _familyImageUrl(skus),
        boxPrice: _number(representative['precio_caja']),
        publicBoxPrice: _number(representative['precio_reventa']),
        piecesPerBox: _number(representative['piezas_caja'], fallback: 1),
        skus: skus,
      );
    }).toList();
  }

  List<_CatalogFamily> get filteredFamilies {
    final normalizedQuery = query.toLowerCase().trim();

    return families.where((family) {
      final matchesSearch =
          normalizedQuery.isEmpty ||
          family.searchText.contains(normalizedQuery);
      final matchesBrand =
          selectedBrand.isEmpty || family.brand == selectedBrand;
      final matchesFamily =
          selectedFamily.isEmpty || family.family == selectedFamily;

      return matchesSearch && matchesBrand && matchesFamily;
    }).toList();
  }

  List<String> get brandFilters {
    final brands =
        families
            .map((family) => family.brand)
            .where((brand) => brand.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    return brands;
  }

  List<String> get familyFilters {
    final values =
        families
            .map((family) => family.family)
            .where((family) => family.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

    return values;
  }

  Map<String, dynamic> _representativeProduct(List<Map<String, dynamic>> skus) {
    return skus.firstWhere(
      (product) => _familyImageUrl([product]) != null,
      orElse: () => skus.first,
    );
  }

  String _familyTitle(Map<String, dynamic> product) {
    final explicitName = _firstText([
      product['nombre_maestro'],
      product['nombre_familia'],
      product['familia'],
      product['producto_maestro'],
      product['nombre_catalogo'],
    ]);

    if (explicitName.isNotEmpty) return explicitName;

    final brand = _text(product['marca'] ?? product['brand']);
    final presentation = _text(
      product['presentacion'] ?? product['presentation'],
    );

    if (brand.isNotEmpty && presentation.isNotEmpty) {
      return '$brand $presentation';
    }

    return _text(product['nombre'] ?? product['name']);
  }

  String _familyFilterLabel(Map<String, dynamic> product) {
    return _firstText([
      product['nombre_familia'],
      product['familia'],
      product['categoria'],
      product['category'],
      product['presentacion'],
    ]);
  }

  String? _familyImageUrl(List<Map<String, dynamic>> skus) {
    for (final product in skus) {
      final image = _firstText([
        product['imagen'],
        product['image'],
        product['image_url'],
        product['url_imagen'],
      ]);

      if (image.isNotEmpty) return image;
    }

    return null;
  }

  String _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = _text(value);
      if (text.isNotEmpty) return text;
    }

    return '';
  }

  String _text(Object? value) {
    return value?.toString().trim() ?? '';
  }

  double _number(Object? value, {double fallback = 0}) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cat\u00e1logo Maestro')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
              itemCount: filteredFamilies.length + 1,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return _CatalogControls(
                    controller: searchController,
                    query: query,
                    selectedBrand: selectedBrand,
                    selectedFamily: selectedFamily,
                    brands: brandFilters,
                    families: familyFilters,
                    resultCount: filteredFamilies.length,
                    onQueryChanged: (value) => setState(() => query = value),
                    onBrandSelected: (value) {
                      setState(() {
                        selectedBrand = selectedBrand == value ? '' : value;
                      });
                    },
                    onFamilySelected: (value) {
                      setState(() {
                        selectedFamily = selectedFamily == value ? '' : value;
                      });
                    },
                    onClear: () {
                      setState(() {
                        query = '';
                        selectedBrand = '';
                        selectedFamily = '';
                        searchController.clear();
                      });
                    },
                  );
                }

                final family = filteredFamilies[index - 1];
                final unitPrice = family.boxPrice / family.piecesPerBox;
                final publicUnitPrice =
                    family.publicBoxPrice / family.piecesPerBox;

                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 6),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _FamilyVisual(family: family),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                family.title,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 14,
                                runSpacing: 8,
                                children: [
                                  _CommercialFact(
                                    label: 'Caja',
                                    value:
                                        '\$${family.boxPrice.toStringAsFixed(2)}',
                                  ),
                                  _CommercialFact(
                                    label: 'Pieza',
                                    value: '\$${unitPrice.toStringAsFixed(2)}',
                                  ),
                                  _CommercialFact(
                                    label: 'Publico caja',
                                    value:
                                        '\$${family.publicBoxPrice.toStringAsFixed(2)}',
                                  ),
                                  _CommercialFact(
                                    label: 'Publico pieza',
                                    value:
                                        '\$${publicUnitPrice.toStringAsFixed(2)}',
                                  ),
                                  _CommercialFact(
                                    label: 'Pzs/caja',
                                    value: family.piecesPerBox.toStringAsFixed(
                                      0,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _CatalogFamily {
  final String masterId;
  final String title;
  final String brand;
  final String family;
  final String? imageUrl;
  final double boxPrice;
  final double publicBoxPrice;
  final double piecesPerBox;
  final List<Map<String, dynamic>> skus;

  const _CatalogFamily({
    required this.masterId,
    required this.title,
    required this.brand,
    required this.family,
    required this.imageUrl,
    required this.boxPrice,
    required this.publicBoxPrice,
    required this.piecesPerBox,
    required this.skus,
  });

  String get searchText {
    return [
      masterId,
      title,
      brand,
      family,
      ...skus.expand((sku) => sku.values.map((value) => value.toString())),
    ].join(' ').toLowerCase();
  }
}

class _CatalogControls extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final String selectedBrand;
  final String selectedFamily;
  final List<String> brands;
  final List<String> families;
  final int resultCount;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String> onBrandSelected;
  final ValueChanged<String> onFamilySelected;
  final VoidCallback onClear;

  const _CatalogControls({
    required this.controller,
    required this.query,
    required this.selectedBrand,
    required this.selectedFamily,
    required this.brands,
    required this.families,
    required this.resultCount,
    required this.onQueryChanged,
    required this.onBrandSelected,
    required this.onFamilySelected,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final hasFilters =
        query.isNotEmpty ||
        selectedBrand.isNotEmpty ||
        selectedFamily.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            onChanged: onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar producto, marca o presentacion',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: hasFilters
                  ? IconButton(
                      tooltip: 'Limpiar filtros',
                      icon: const Icon(Icons.close),
                      onPressed: onClear,
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFD9E0D3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFD9E0D3)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _FilterStrip(
            title: 'Marca',
            values: brands,
            selectedValue: selectedBrand,
            onSelected: onBrandSelected,
          ),
          const SizedBox(height: 8),
          _FilterStrip(
            title: 'Familia',
            values: families,
            selectedValue: selectedFamily,
            onSelected: onFamilySelected,
          ),
          const SizedBox(height: 8),
          Text(
            '$resultCount productos agrupados',
            style: const TextStyle(
              color: Color(0xFF637062),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterStrip extends StatelessWidget {
  final String title;
  final List<String> values;
  final String selectedValue;
  final ValueChanged<String> onSelected;

  const _FilterStrip({
    required this.title,
    required this.values,
    required this.selectedValue,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: values.length + 1,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Center(
              child: Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF637062),
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            );
          }

          final value = values[index - 1];
          final selected = value == selectedValue;

          return ChoiceChip(
            label: Text(value),
            selected: selected,
            onSelected: (_) => onSelected(value),
            visualDensity: VisualDensity.compact,
            labelStyle: TextStyle(
              color: selected ? Colors.white : const Color(0xFF17231B),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
            selectedColor: const Color(0xFF2D6A4F),
            backgroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFFD9E0D3)),
          );
        },
      ),
    );
  }
}

class _CommercialFact extends StatelessWidget {
  final String label;
  final String value;

  const _CommercialFact({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3EE),
        borderRadius: BorderRadius.circular(8),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(color: Color(0xFF17231B), fontSize: 12),
          children: [
            TextSpan(
              text: '$label ',
              style: const TextStyle(
                color: Color(0xFF637062),
                fontWeight: FontWeight.w800,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}

class _FamilyVisual extends StatelessWidget {
  final _CatalogFamily family;

  const _FamilyVisual({required this.family});

  @override
  Widget build(BuildContext context) {
    final imageUrl = family.imageUrl;

    if (imageUrl != null && imageUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          imageUrl,
          width: 76,
          height: 76,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) =>
              _BrandLogo(family: family),
        ),
      );
    }

    return _BrandLogo(family: family);
  }
}

class _BrandLogo extends StatelessWidget {
  final _CatalogFamily family;

  const _BrandLogo({required this.family});

  @override
  Widget build(BuildContext context) {
    final brand = family.brand.isEmpty ? family.title : family.brand;

    return Container(
      width: 76,
      height: 76,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _brandColor(brand),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        brand,
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Color _brandColor(String brand) {
    final normalized = brand.toLowerCase();

    if (normalized.contains('jarritos')) return const Color(0xFF1F8F4A);
    if (normalized.contains('red cola')) return const Color(0xFFC42127);
    if (normalized.contains('skarch')) return const Color(0xFF0F76BC);
    if (normalized.contains('sidral')) return const Color(0xFFC96C1C);
    if (normalized.contains('mineralita')) return const Color(0xFF2B7C92);

    return const Color(0xFF455A64);
  }
}
