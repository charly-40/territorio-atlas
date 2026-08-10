class ProductNameService {
  static String fromCatalog({
    required int productId,
    required String brand,
    required String presentation,
    Map<int, dynamic>? catalog,
  }) {
    final product = catalog?[productId];

    if (product is Map) {
      final name = _firstText([
        product['nombre'],
        product['name'],
        product['nombre_catalogo'],
        product['nombre_maestro'],
        product['descripcion'],
        product['description'],
      ]);

      if (name.isNotEmpty) {
        return name;
      }
    }

    return format(
      brand: brand,
      presentation: presentation,
      productId: productId,
    );
  }

  static String format({
    required String brand,
    required String presentation,
    int productId = 0,
  }) {
    final key =
        '${brand.toUpperCase()} '
        '${presentation.toUpperCase()}';

    final skuNames = {
      6432: 'Jarritos Mandarina 2L',
      6832: 'Jarritos Pina 2L',
      6382: 'Jarritos Limon 2L',
    };

    final skuName = skuNames[productId];

    if (skuName != null) {
      return skuName;
    }

    const names = {
      'RDCOLA 600RC': 'Red Cola 600ml',

      'JARRIT 2LJAR': 'Jarritos 2L',

      'SKARCH 1.0L': 'Skarch 1L',

      'SKARCH 1.5LT': 'Skarch 1.5L',

      'RDCOLA 3.0L': 'Red Cola 3L "GORDA"',

      'JARRIT 600JAR': 'Jarritos 600ml',

      'RDCOLA 2.0LT': 'Red Cola 2L "FLACA"',

      'SABRO 900ML': 'Sabrole 900ml',

      'MNRLT 355ML': 'Mineralita lata',

      'MNRLT 2LOTR': 'Mineralita 2L',

      'MNRLT LAT8OZ': 'Mineralita mini lata',

      'SKARCH 10LTS': 'Skarch 10L',

      'MNRLT 600ML': 'Mineralita 600ml',

      'SKARCH 600ML': 'Skarch 600ml',

      'FRUTAL 1.5SK': 'Skarch Frutale 1.5L',

      'FRUTAL 1LSF': 'Skarch Frutale 1L',

      'JARRIT LAT8OZ': 'Jarritos mini lata',

      'JARRIT 400ML': 'Jarritos vidrio',

      'SKARCH 330ML': 'Skarch 330ml',

      'SIDRAL 2LJAR': 'Sidral 2L',

      'SIDRAL 335ML': 'Sidral vidrio',

      'RDCOLA 355JAR': 'Red Cola lata',

      'RDCOLA LAT8OZ': 'Red Cola mini lata',

      'RLIGHT 500 ML': 'Red Cola Light 500ml',

      'ZUBBA 2LJAR': 'Zubba 2L',

      'FRUTAL 600SF': 'Skarch Frutale 600ml',

      'JARRIT 355JAR': 'Jarritos lata',

      'SIDRAL 600JAR': 'Sidral 600ml',
    };

    return names[key] ?? key;
  }

  static String _firstText(List<Object?> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';

      if (text.isNotEmpty) {
        return text;
      }
    }

    return '';
  }
}
