class ChangeLogConsolidator {
  static List<Map<String, dynamic>> consolidate(
    List<Map<String, dynamic>> changes,
  ) {
    // 🔴 IMPORTANTE: ordenar ASC (más viejo primero)
    final List<Map<String, dynamic>> lista = List.from(changes);

    lista.sort(
      (a, b) =>
          a['created_at'].toString().compareTo(b['created_at'].toString()),
    );

    final Map<String, Map<String, dynamic>> result = {};

    for (var c in lista) {
      final externalId = (c['external_id'] ?? '').toString();
      if (externalId.isEmpty) continue;

      final businessName = c['business_name'] ?? '';

      result.putIfAbsent(externalId, () {
        return {
          'external_id': externalId,
          'business_name': businessName,
          'cambios': <String, Map<String, String>>{},
        };
      });

      final cliente = result[externalId]!;
      final cambios = cliente['cambios'] as Map<String, Map<String, String>>;

      final type = c['change_type'] ?? '';
      final oldValue = (c['old_value'] ?? '').toString();
      final newValue = (c['new_value'] ?? '').toString();

      final campo = _mapType(type);
      if (campo == null) continue;

      // 🔴 ignorar basura
      if (oldValue == newValue && oldValue.isNotEmpty) continue;

      if (!cambios.containsKey(campo)) {
        cambios[campo] = {'before': oldValue, 'after': newValue};
      } else {
        // 🔴 SOLO actualizar AFTER
        cambios[campo]!['after'] = newValue;
      }
    }

    return result.values.toList();
  }

  static String? _mapType(String type) {
    switch (type) {
      case 'route_changed':
        return 'route';

      case 'frequency_changed':
        return 'frequency';

      case 'client_name_changed':
        return 'client_name';

      case 'name_changed':
        return 'business_name';

      case 'address_changed':
        return 'address';

      case 'observations_changed':
        return 'observations';

      case 'move_location':
        return 'location';

      default:
        return null;
    }
  }
}
