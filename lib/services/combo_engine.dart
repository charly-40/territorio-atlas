import '../models/order_capture.dart';
import 'commercial_context_resolver.dart';
import 'commercial_data_access.dart';
import 'product_availability_resolver.dart';
import 'product_code_normalizer.dart';

class ComboCandidate {
  final String folio;
  final String productCode;
  final String unitCode;
  final String description;
  final String detail;
  final num effectiveUnitPrice;

  const ComboCandidate({
    required this.folio,
    required this.productCode,
    required this.unitCode,
    required this.description,
    required this.detail,
    required this.effectiveUnitPrice,
  });

  String get label {
    final main = description.isEmpty ? detail : description;
    return main.isEmpty ? folio : '$folio - $main';
  }
}

class ComboEngine {
  final CommercialDataReader _dataAccess;

  const ComboEngine(this._dataAccess);

  Future<List<ComboCandidate>> candidatesForProducts({
    required CommercialContext context,
    required Iterable<AvailableProduct> products,
  }) async {
    final rows = await _optionalRows('SELECT * FROM VTA_COMBOS');
    if (rows.isEmpty) return const [];

    final candidatesByKey = <String, ComboCandidate>{};

    for (final product in products) {
      for (final line in _candidateLinesForProduct(product)) {
        for (final row in rows) {
          if (!_rowMatchesLine(row, line)) continue;

          final folio = _text(row['VTADEN_FOLIO_K']);
          if (folio.isEmpty) continue;

          final effectivePrice = _number(row['VTADCD_PRECIO']);
          if (effectivePrice == null || effectivePrice <= 0) continue;

          final key = [
            line.baseProductCode,
            line.productCode,
            line.unitCode,
            folio,
          ].join('|');
          candidatesByKey.putIfAbsent(key, () {
            return ComboCandidate(
              folio: folio,
              productCode: line.baseProductCode,
              unitCode: line.unitCode,
              description: _text(row['VTADEN_DESCRIPCION']),
              detail: _candidateDetail(row),
              effectiveUnitPrice: effectivePrice,
            );
          });
        }
      }
    }

    final candidates = candidatesByKey.values.toList(growable: false)
      ..sort((a, b) {
        final byProduct = a.productCode.compareTo(b.productCode);
        if (byProduct != 0) return byProduct;
        final byFolio = a.folio.compareTo(b.folio);
        if (byFolio != 0) return byFolio;
        return a.unitCode.compareTo(b.unitCode);
      });
    return List<ComboCandidate>.unmodifiable(candidates);
  }

  Future<ComboState> evaluate({
    required CommercialContext context,
    required OrderDraft draft,
  }) async {
    final rows = await _optionalRows('SELECT * FROM VTA_COMBOS');
    final applications = <String, ComboLineApplication>{};
    final invalidReasons = <String, String>{};
    final blockingErrors = <ComboValidationError>[];
    final comboTimes = <String, int>{};

    final comboFolios = draft.lines
        .map((line) => line.comboFolio)
        .map(OrderDraftLine.normalizeComboFolio)
        .whereType<String>()
        .toSet();

    for (final folio in comboFolios) {
      final comboRows = rows
          .where((row) => _text(row['VTADEN_FOLIO_K']) == folio)
          .toList(growable: false);

      if (comboRows.isEmpty) {
        _addBlockingError(
          blockingErrors,
          invalidReasons,
          ComboValidationError(
            folio: folio,
            kind: ComboValidationErrorKind.missingDefinition,
            message: 'Folio de combo $folio no existe en VTA_COMBOS.',
          ),
        );
        continue;
      }

      final folioLines = draft.lines
          .where((line) => line.normalizedComboFolio == folio)
          .toList(growable: false);

      if (!_validateSupportedDefinition(folio, comboRows, blockingErrors)) {
        _syncInvalidReasons(invalidReasons, blockingErrors);
        continue;
      }
      if (!_validateBlockedProducts(
        folio,
        comboRows,
        folioLines,
        blockingErrors,
      )) {
        _syncInvalidReasons(invalidReasons, blockingErrors);
        continue;
      }
      if (!_validateRange(folio, comboRows, folioLines, blockingErrors)) {
        _syncInvalidReasons(invalidReasons, blockingErrors);
        continue;
      }

      final cycleResult = _resolveCompleteCycles(
        folio: folio,
        comboRows: comboRows,
        folioLines: folioLines,
      );
      if (!cycleResult.isValid) {
        _addBlockingError(
          blockingErrors,
          invalidReasons,
          ComboValidationError(
            folio: folio,
            kind: cycleResult.errorKind,
            message: cycleResult.errorMessage,
          ),
        );
        continue;
      }

      comboTimes[folio] = cycleResult.comboTimes;
      for (final entry in cycleResult.applications.entries) {
        applications[entry.key.commercialIdentityKey] = ComboLineApplication(
          folio: folio,
          effectiveUnitPrice: entry.value.effectiveUnitPrice,
          comboTimes: cycleResult.comboTimes,
          appliedPieces: entry.value.appliedPieces,
          configuredUnitQuantity: entry.value.configuredUnitQuantity,
        );
      }
    }

    return ComboState(
      sourceRows: rows,
      comboTimesByFolio: Map.unmodifiable(comboTimes),
      applicationsByLineKey: Map.unmodifiable(applications),
      invalidReasonsByFolio: Map.unmodifiable(invalidReasons),
      blockingErrors: List<ComboValidationError>.unmodifiable(blockingErrors),
      notes: _notes(rows, applications, invalidReasons, comboTimes),
    );
  }

  List<String> _notes(
    List<Map<String, Object?>> rows,
    Map<String, ComboLineApplication> applications,
    Map<String, String> invalidReasons,
    Map<String, int> comboTimes,
  ) {
    if (rows.isEmpty) {
      return const ['[NO CONFIRMADO] No se encontro configuracion VTA_COMBOS.'];
    }
    final notes = <String>[
      '[CONFIRMADO] Configuracion VTA_COMBOS leida para evaluar folios capturados.',
    ];
    if (applications.isNotEmpty) {
      notes.add(
        '[CONFIRMADO] VTADCD_PRECIO aplicado como precio efectivo de combo en lineas coincidentes.',
      );
    }
    if (comboTimes.isNotEmpty) {
      notes.add(
        '[DECISION TA] comboTimes representa aplicaciones completas validadas sin sobrantes promocionales.',
      );
    }
    if (invalidReasons.isNotEmpty) {
      notes.add(
        '[DECISION TA] Algunos folios capturados no validaron completamente; no se aplico precio de combo.',
      );
    }
    return List<String>.unmodifiable(notes);
  }

  bool _validateSupportedDefinition(
    String folio,
    List<Map<String, Object?>> comboRows,
    List<ComboValidationError> errors,
  ) {
    for (final row in comboRows) {
      final linkedRow = _integer(row['VTADCD_RENGLON_OR']) ?? 0;
      if (linkedRow != 0) {
        errors.add(
          ComboValidationError(
            folio: folio,
            kind: ComboValidationErrorKind.unsupportedDefinition,
            message:
                'Folio de combo $folio usa VTADCD_RENGLON_OR; regla no soportada por TA.',
          ),
        );
        return false;
      }
    }
    return true;
  }

  bool _validateBlockedProducts(
    String folio,
    List<Map<String, Object?>> comboRows,
    List<OrderDraftLine> folioLines,
    List<ComboValidationError> errors,
  ) {
    for (final row in comboRows) {
      final blocksProducts = (_integer(row['CIVTADEN_BLOQUEAPROD']) ?? 0) == 1;
      if (!blocksProducts) continue;
      final blockedRaw = _text(row['CIVTADEN_PRODBLOQUEADO']);
      if (blockedRaw.isEmpty) continue;

      for (final line in folioLines) {
        if (!_blockedProductsContain(blockedRaw, line)) continue;
        errors.add(
          ComboValidationError(
            folio: folio,
            kind: ComboValidationErrorKind.blockedProduct,
            message:
                'Folio de combo $folio bloquea el producto ${line.productCode}.',
          ),
        );
        return false;
      }
    }
    return true;
  }

  bool _validateRange(
    String folio,
    List<Map<String, Object?>> comboRows,
    List<OrderDraftLine> folioLines,
    List<ComboValidationError> errors,
  ) {
    final rangeRows = comboRows
        .where((row) => (_integer(row['CIVTADEN_VERIFICACIONRANGO']) ?? 0) > 0)
        .toList(growable: false);
    if (rangeRows.isEmpty) return true;

    final row = rangeRows.first;
    final mode = _integer(row['CIVTADEN_VERIFICACIONRANGO']) ?? 0;
    final lower = _number(row['CIVTADEN_INFERIORMAYOROIGUAL']) ?? 0;
    final upper = _number(row['CIVTADEN_SUPERIORMENOR']) ?? 0;
    final capturedBoxes = folioLines.fold<num>(
      0,
      (total, line) => total + line.unitQuantity,
    );

    var isInvalid = false;
    switch (mode) {
      case 1:
        isInvalid = capturedBoxes < lower;
        break;
      case 2:
        isInvalid = capturedBoxes > upper;
        break;
      case 3:
        isInvalid = capturedBoxes < lower || capturedBoxes > upper;
        break;
      default:
        errors.add(
          ComboValidationError(
            folio: folio,
            kind: ComboValidationErrorKind.unsupportedDefinition,
            message:
                'Folio de combo $folio usa verificacion de rango no soportada: $mode.',
          ),
        );
        return false;
    }

    if (!isInvalid) return true;
    errors.add(
      ComboValidationError(
        folio: folio,
        kind: ComboValidationErrorKind.range,
        message:
            'Folio de combo $folio no cumple el rango requerido de cantidad.',
      ),
    );
    return false;
  }

  _ComboCycleResult _resolveCompleteCycles({
    required String folio,
    required List<Map<String, Object?>> comboRows,
    required List<OrderDraftLine> folioLines,
  }) {
    if (folioLines.isEmpty) {
      return _ComboCycleResult.invalid(
        kind: ComboValidationErrorKind.missingRequirement,
        message: 'Folio de combo $folio no tiene lineas capturadas.',
      );
    }

    final availablePieces = <OrderDraftLine, num>{
      for (final line in folioLines) line: _capturedPieces(line),
    };
    final appliedPiecesByLine = <OrderDraftLine, num>{};
    final priceByLine = <OrderDraftLine, num>{};
    final configuredUnitQuantityByLine = <OrderDraftLine, num>{};
    final unusableConfiguredUnitQuantityLines = <OrderDraftLine>{};
    var comboTimes = 0;

    while (true) {
      final availableAfterCycle = Map<OrderDraftLine, num>.from(
        availablePieces,
      );
      final cycleAppliedPiecesByLine = <OrderDraftLine, num>{};
      final cyclePriceByLine = <OrderDraftLine, num>{};
      final cycleConfiguredUnitQuantityByLine = <OrderDraftLine, num>{};
      final cycleUnusableConfiguredUnitQuantityLines = <OrderDraftLine>{};
      var cycleCanApply = true;

      for (final row in comboRows) {
        final requiredPieces = _requiredPieces(row);
        if (requiredPieces <= 0) {
          return _ComboCycleResult.invalid(
            kind: ComboValidationErrorKind.missingRequirement,
            message:
                'Folio de combo $folio tiene una cantidad requerida no valida.',
          );
        }

        final effectivePrice = _number(row['VTADCD_PRECIO']);
        if (effectivePrice == null || effectivePrice <= 0) {
          return _ComboCycleResult.invalid(
            kind: ComboValidationErrorKind.invalidPrice,
            message: 'Folio de combo $folio no tiene VTADCD_PRECIO valido.',
          );
        }

        final configuredUnitQuantity = _configuredUnitQuantity(row);

        final matchedLines = folioLines
            .where(
              (line) =>
                  _rowMatchesLine(row, line) &&
                  (availableAfterCycle[line] ?? 0) > 0,
            )
            .toList(growable: false);

        var remainingPieces = requiredPieces;
        for (final line in matchedLines) {
          if (remainingPieces <= 0) break;
          final available = availableAfterCycle[line] ?? 0;
          final consumed = available < remainingPieces
              ? available
              : remainingPieces;
          if (consumed <= 0) continue;

          availableAfterCycle[line] = available - consumed;
          cycleAppliedPiecesByLine[line] =
              (cycleAppliedPiecesByLine[line] ?? 0) + consumed;
          if (!cycleUnusableConfiguredUnitQuantityLines.contains(line)) {
            final currentQuantity = cycleConfiguredUnitQuantityByLine[line];
            if (configuredUnitQuantity == null ||
                (currentQuantity != null &&
                    currentQuantity != configuredUnitQuantity)) {
              cycleConfiguredUnitQuantityByLine.remove(line);
              cycleUnusableConfiguredUnitQuantityLines.add(line);
            } else {
              cycleConfiguredUnitQuantityByLine[line] =
                  configuredUnitQuantity;
            }
          }
          final previousPrice = cyclePriceByLine[line];
          if (previousPrice != null && previousPrice != effectivePrice) {
            return _ComboCycleResult.invalid(
              kind: ComboValidationErrorKind.unsupportedDefinition,
              message:
                  'Folio de combo $folio asigna mas de un VTADCD_PRECIO a una misma linea.',
            );
          }
          cyclePriceByLine[line] = effectivePrice;
          remainingPieces -= consumed;
        }

        if (remainingPieces > 0) {
          cycleCanApply = false;
          break;
        }
      }

      if (!cycleCanApply) break;

      comboTimes++;
      availablePieces
        ..clear()
        ..addAll(availableAfterCycle);

      for (final entry in cycleAppliedPiecesByLine.entries) {
        appliedPiecesByLine[entry.key] =
            (appliedPiecesByLine[entry.key] ?? 0) + entry.value;
      }
      for (final entry in cyclePriceByLine.entries) {
        priceByLine.putIfAbsent(entry.key, () => entry.value);
      }
      for (final line in cycleAppliedPiecesByLine.keys) {
        if (unusableConfiguredUnitQuantityLines.contains(line)) continue;

        final cycleQuantity = cycleConfiguredUnitQuantityByLine[line];
        if (cycleUnusableConfiguredUnitQuantityLines.contains(line) ||
            cycleQuantity == null ||
            (configuredUnitQuantityByLine[line] != null &&
                configuredUnitQuantityByLine[line] != cycleQuantity)) {
          configuredUnitQuantityByLine.remove(line);
          unusableConfiguredUnitQuantityLines.add(line);
        } else {
          configuredUnitQuantityByLine[line] = cycleQuantity;
        }
      }
    }

    if (comboTimes == 0) {
      return _ComboCycleResult.invalid(
        kind: ComboValidationErrorKind.missingRequirement,
        message:
            'Folio de combo $folio no cumple la combinacion o cantidad requerida.',
      );
    }

    final leftovers = availablePieces.values.fold<num>(
      0,
      (total, pieces) => total + pieces,
    );
    if (leftovers > 0) {
      return _ComboCycleResult.invalid(
        kind: ComboValidationErrorKind.incompleteCycle,
        message:
            'Folio de combo $folio tiene cantidad sobrante que no forma un ciclo completo.',
      );
    }

    final applications = <OrderDraftLine, _PendingComboApplication>{};
    for (final line in folioLines) {
      final effectivePrice = priceByLine[line];
      if (effectivePrice == null) {
        return _ComboCycleResult.invalid(
          kind: ComboValidationErrorKind.missingRequirement,
          message:
              'Folio de combo $folio contiene una linea que no participa en un ciclo completo.',
        );
      }
      applications[line] = _PendingComboApplication(
        effectiveUnitPrice: effectivePrice,
        appliedPieces: appliedPiecesByLine[line] ?? 0,
        configuredUnitQuantity: unusableConfiguredUnitQuantityLines.contains(
          line,
        )
            ? null
            : configuredUnitQuantityByLine[line],
      );
    }

    return _ComboCycleResult.valid(
      comboTimes: comboTimes,
      applications: applications,
    );
  }

  bool _rowMatchesLine(Map<String, Object?> row, OrderDraftLine line) {
    return _filterMatches(row, 'VTADCD_TIPOCAMPO', 'VTADCD_CAMPO', line) &&
        _filterMatches(row, 'VTADCD_TIPOCAMPO2', 'VTADCD_CAMPO2', line) &&
        _filterMatches(row, 'VTADCD_TIPOCAMPO3', 'VTADCD_CAMPO3', line);
  }

  bool _filterMatches(
    Map<String, Object?> row,
    String typeColumn,
    String valueColumn,
    OrderDraftLine line,
  ) {
    final type = _integer(row[typeColumn]);
    final value = _text(row[valueColumn]);
    if (type == null || type == 0 || value.isEmpty) return true;

    switch (type) {
      case 1:
        return value == line.productCode || value == line.baseProductCode;
      case 2:
        return value == _field(line, 'PROMAR_CODIGO_K');
      case 3:
        return _matchesAnyField(line, value, const [
          'PROPRE_CODIGO_K',
          'PRODUC_PRESENTACION',
          'PRESENTACION',
        ]);
      case 4:
        return value == _field(line, 'PRODUC_COMBOAGP1');
      case 5:
        return value == _field(line, 'PRODUC_COMBOAGP2');
      case 6:
        return value == _field(line, 'PRODUC_COMBOAGP3');
      default:
        return false;
    }
  }

  bool _matchesAnyField(
    OrderDraftLine line,
    String value,
    List<String> fields,
  ) {
    for (final field in fields) {
      if (value == _field(line, field)) return true;
    }
    return false;
  }

  bool _blockedProductsContain(String blockedRaw, OrderDraftLine line) {
    final tokens = blockedRaw
        .split(RegExp(r'[,;\s]+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet();
    if (tokens.contains(line.productCode) ||
        tokens.contains(line.baseProductCode)) {
      return true;
    }
    return blockedRaw.contains(line.productCode) ||
        blockedRaw.contains(line.baseProductCode);
  }

  void _addBlockingError(
    List<ComboValidationError> errors,
    Map<String, String> invalidReasons,
    ComboValidationError error,
  ) {
    errors.add(error);
    invalidReasons.update(
      error.folio,
      (current) => current.contains(error.message)
          ? current
          : '$current ${error.message}',
      ifAbsent: () => error.message,
    );
  }

  void _syncInvalidReasons(
    Map<String, String> invalidReasons,
    List<ComboValidationError> errors,
  ) {
    for (final error in errors) {
      invalidReasons.update(
        error.folio,
        (current) => current.contains(error.message)
            ? current
            : '$current ${error.message}',
        ifAbsent: () => error.message,
      );
    }
  }

  String _field(OrderDraftLine line, String key) {
    return _text(line.productFields[key]);
  }

  num _requiredPieces(Map<String, Object?> row) {
    final quantity = _number(row['VTADCD_CANTIDAD']) ?? 0;
    final pieces = _number(row['VTADCD_CANTIDADPZA']) ?? 0;
    final baseUnit = _number(row['VTADCD_UNDBASE']) ?? 1;
    return (quantity * baseUnit) + pieces;
  }

  num? _configuredUnitQuantity(Map<String, Object?> row) {
    final quantity = _number(row['VTADCD_CANTIDAD']);
    if (quantity == null || !quantity.isFinite || quantity <= 0) return null;
    return quantity;
  }

  num _capturedPieces(OrderDraftLine line) {
    return (line.unitQuantity * line.piecesPerUnit) + line.pieceQuantity;
  }

  Iterable<OrderDraftLine> _candidateLinesForProduct(AvailableProduct product) {
    final normalized = const ProductCodeNormalizer().normalize(
      product.productCode,
    );
    if (normalized.originalCode.isEmpty) return const [];

    final lines = <OrderDraftLine>[];
    for (final multiple in product.multiples) {
      final unitCode = multiple.unitCode?.trim() ?? '';
      if (unitCode.isEmpty) continue;
      final piecesPerUnit = multiple.piecesPerUnit ?? 1;
      lines.add(
        OrderDraftLine(
          productCode: normalized.originalCode,
          baseProductCode: normalized.baseCode,
          variantCode: normalized.variantCode,
          productName: _productName(product.productFields),
          unitCode: unitCode,
          unitQuantity: 1,
          pieceQuantity: 0,
          multiplier: multiple.multiplier ?? 1,
          isBaseUnit: (multiple.multiplier ?? 1) == 1,
          piecesPerUnit: piecesPerUnit,
          minimumSaleUnit: 1,
          productFields: product.productFields,
        ),
      );
    }
    return lines;
  }

  String _candidateDetail(Map<String, Object?> row) {
    final parts = <String>[];
    for (final column in const [
      'VTADCD_CAMPO',
      'VTADCD_CAMPO2',
      'VTADCD_CAMPO3',
    ]) {
      final value = _text(row[column]);
      if (value.isNotEmpty && !parts.contains(value)) {
        parts.add(value);
      }
    }
    final quantity = _number(row['VTADCD_CANTIDAD']) ?? 0;
    final pieces = _number(row['VTADCD_CANTIDADPZA']) ?? 0;
    if (quantity > 0) parts.add('cantidad $quantity');
    if (pieces > 0) parts.add('piezas $pieces');
    final price = _number(row['VTADCD_PRECIO']);
    if (price != null && price > 0) {
      parts.add('precio ${price.toStringAsFixed(2)}');
    }
    return parts.join(' / ');
  }

  String _productName(Map<String, Object?> fields) {
    for (final key in const [
      'PRODUC_DESCRIPCION',
      'PRODUC_DESCRIP',
      'PRODUC_NOMBRE',
      'PRODUC_DESCCORTA',
      'PRODUC_DESCRIPCION_LARGA',
    ]) {
      final value = _text(fields[key]);
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  int? _integer(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString().trim() ?? '');
  }

  num? _number(Object? value) {
    if (value is num) return value;
    return num.tryParse(value?.toString().trim() ?? '');
  }

  String _text(Object? value) {
    return value?.toString().trim() ?? '';
  }

  Future<List<Map<String, Object?>>> _optionalRows(String sql) async {
    final dataAccess = _dataAccess;
    if (dataAccess is! CommercialDynamicDataReader) {
      return const [];
    }
    try {
      return await (dataAccess as CommercialDynamicDataReader).selectRows(sql);
    } on CommercialDataAccessException {
      return const [];
    }
  }
}

class _ComboCycleResult {
  final bool isValid;
  final int comboTimes;
  final Map<OrderDraftLine, _PendingComboApplication> applications;
  final ComboValidationErrorKind errorKind;
  final String errorMessage;

  const _ComboCycleResult.valid({
    required this.comboTimes,
    required this.applications,
  }) : isValid = true,
       errorKind = ComboValidationErrorKind.missingRequirement,
       errorMessage = '';

  const _ComboCycleResult.invalid({
    required ComboValidationErrorKind kind,
    required String message,
  }) : isValid = false,
       comboTimes = 0,
       applications = const {},
       errorKind = kind,
       errorMessage = message;
}

class _PendingComboApplication {
  final num effectiveUnitPrice;
  final num appliedPieces;
  final num? configuredUnitQuantity;

  const _PendingComboApplication({
    required this.effectiveUnitPrice,
    required this.appliedPieces,
    required this.configuredUnitQuantity,
  });
}
