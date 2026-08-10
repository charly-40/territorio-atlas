import '../models/editable_order.dart';
import '../models/order_validation_result.dart';
import 'commercial_catalog_service.dart';

class OrderValidationEngine {
  final CommercialCatalogService commercialCatalog;

  const OrderValidationEngine({required this.commercialCatalog});

  OrderValidationResult validate(EditableOrder order) {
    final errors = <OrderValidationIssue>[];
    final warnings = <OrderValidationIssue>[];
    final suggestions = <OrderValidationIssue>[];
    final groups = _groupLinesByProfile(order.lines);

    for (final line in order.lines) {
      final product = commercialCatalog.getProduct(line.productId);
      final profile = commercialCatalog.getCommercialProfile(line.productId);

      if (product == null || profile == null) {
        errors.add(
          OrderValidationIssue(
            productId: line.productId,
            affectedTarget: line.productName,
            description: 'Producto sin perfil comercial disponible.',
            currentQuantityPieces: line.quantityPieces,
            requiredQuantityPieces: 0,
            violatedRule: 'perfil_comercial',
          ),
        );
        continue;
      }

      if (profile.modoCaptura == 'producto') {
        _validateProductLine(line, profile, errors, suggestions);
      }

      if (!profile.mostrarSabores && line.showFlavors) {
        warnings.add(
          OrderValidationIssue(
            productId: line.productId,
            affectedTarget: line.productName,
            description: 'El perfil comercial indica no mostrar sabores.',
            currentQuantityPieces: line.quantityPieces,
            requiredQuantityPieces: line.quantityPieces,
            violatedRule: 'mostrar_sabores',
          ),
        );
      }
    }

    for (final entry in groups.entries) {
      final lines = entry.value;
      final firstLine = lines.first;
      final profile = commercialCatalog.getCommercialProfile(
        firstLine.productId,
      );

      if (profile == null) {
        continue;
      }

      _validateGroup(lines, profile, errors, warnings, suggestions);
    }

    return OrderValidationResult(
      isValid: errors.isEmpty,
      errors: List<OrderValidationIssue>.unmodifiable(errors),
      warnings: List<OrderValidationIssue>.unmodifiable(warnings),
      suggestions: List<OrderValidationIssue>.unmodifiable(suggestions),
    );
  }

  void _validateProductLine(
    EditableOrderLine line,
    CommercialCatalogProfile profile,
    List<OrderValidationIssue> errors,
    List<OrderValidationIssue> suggestions,
  ) {
    if (line.quantityPieces < profile.capturaMinimaPiezas) {
      errors.add(
        OrderValidationIssue(
          productId: line.productId,
          affectedTarget: line.productName,
          description: 'La captura está por debajo del mínimo permitido.',
          currentQuantityPieces: line.quantityPieces,
          requiredQuantityPieces: profile.capturaMinimaPiezas,
          violatedRule: 'captura_minima_piezas',
        ),
      );
    }

    final increment = profile.effectiveIncrementoPiezas;

    if (!_isMultipleOf(line.quantityPieces, increment)) {
      final next = _nextMultiple(line.quantityPieces, increment);

      errors.add(
        OrderValidationIssue(
          productId: line.productId,
          affectedTarget: line.productName,
          description: 'La cantidad no respeta el incremento permitido.',
          currentQuantityPieces: line.quantityPieces,
          requiredQuantityPieces: next,
          violatedRule: 'incremento_piezas',
        ),
      );
    }

    if (!profile.ventaFraccionada &&
        !_isMultipleOf(line.quantityPieces, profile.unidadVentaPiezas)) {
      final next = _nextMultiple(
        line.quantityPieces,
        profile.unidadVentaPiezas,
      );

      errors.add(
        OrderValidationIssue(
          productId: line.productId,
          affectedTarget: line.productName,
          description: 'La venta no fraccionada exige unidades completas.',
          currentQuantityPieces: line.quantityPieces,
          requiredQuantityPieces: next,
          violatedRule: 'venta_fraccionada',
        ),
      );
    }

    if (line.quantityPieces == profile.capturaMinimaPiezas) {
      suggestions.add(
        OrderValidationIssue(
          productId: line.productId,
          affectedTarget: line.productName,
          description: 'La captura cumple exactamente el mínimo comercial.',
          currentQuantityPieces: line.quantityPieces,
          requiredQuantityPieces: profile.capturaMinimaPiezas,
          violatedRule: 'captura_minima_piezas',
        ),
      );
    }
  }

  void _validateGroup(
    List<EditableOrderLine> lines,
    CommercialCatalogProfile profile,
    List<OrderValidationIssue> errors,
    List<OrderValidationIssue> warnings,
    List<OrderValidationIssue> suggestions,
  ) {
    final totalPieces = lines.fold<int>(
      0,
      (total, line) => total + line.quantityPieces,
    );
    final affectedTarget = profile.key;

    if (profile.modoCaptura == 'familia') {
      if (totalPieces < profile.capturaMinimaPiezas) {
        errors.add(
          OrderValidationIssue(
            productId: null,
            affectedTarget: affectedTarget,
            description: 'La familia está por debajo del mínimo permitido.',
            currentQuantityPieces: totalPieces,
            requiredQuantityPieces: profile.capturaMinimaPiezas,
            violatedRule: 'captura_minima_piezas',
          ),
        );
      }

      if (!_isMultipleOf(totalPieces, profile.effectiveIncrementoPiezas)) {
        errors.add(
          OrderValidationIssue(
            productId: null,
            affectedTarget: affectedTarget,
            description: 'La familia no respeta el incremento permitido.',
            currentQuantityPieces: totalPieces,
            requiredQuantityPieces: _nextMultiple(
              totalPieces,
              profile.effectiveIncrementoPiezas,
            ),
            violatedRule: 'incremento_piezas',
          ),
        );
      }
    }

    if (!profile.permiteSurtido && lines.length > 1) {
      errors.add(
        OrderValidationIssue(
          productId: null,
          affectedTarget: affectedTarget,
          description: 'El perfil no permite surtido entre SKUs.',
          currentQuantityPieces: totalPieces,
          requiredQuantityPieces: totalPieces,
          violatedRule: 'permite_surtido',
        ),
      );
    }

    if (profile.mezclaMarcas.isEmpty) {
      return;
    }

    final invalidBrands = lines.where((line) {
      return !profile.matchesBrand(_normalizeBrand(line.brand));
    }).toList();

    if (invalidBrands.isNotEmpty) {
      warnings.add(
        OrderValidationIssue(
          productId: null,
          affectedTarget: affectedTarget,
          description: 'Hay productos fuera de la mezcla de marcas permitida.',
          currentQuantityPieces: totalPieces,
          requiredQuantityPieces: totalPieces,
          violatedRule: 'mezcla_marcas',
        ),
      );
    }

    if (profile.modoCaptura == 'familia' &&
        profile.permiteSurtido &&
        lines.length == 1 &&
        profile.mostrarSabores) {
      suggestions.add(
        OrderValidationIssue(
          productId: lines.first.productId,
          affectedTarget: affectedTarget,
          description: 'El perfil permite surtido; puede abrirse por sabores.',
          currentQuantityPieces: totalPieces,
          requiredQuantityPieces: totalPieces,
          violatedRule: 'permite_surtido',
        ),
      );
    }
  }

  Map<String, List<EditableOrderLine>> _groupLinesByProfile(
    List<EditableOrderLine> lines,
  ) {
    final grouped = <String, List<EditableOrderLine>>{};

    for (final line in lines) {
      grouped.putIfAbsent(line.profileId, () => []).add(line);
    }

    return grouped;
  }

  bool _isMultipleOf(int value, int increment) {
    if (increment <= 0) {
      return true;
    }

    return value % increment == 0;
  }

  int _nextMultiple(int value, int increment) {
    if (increment <= 0) {
      return value;
    }

    return ((value / increment).ceil() * increment);
  }

  String _normalizeBrand(String value) {
    return value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9.]+'), '').trim();
  }
}
