import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_osm/services/quantity_and_unit_engine.dart';

void main() {
  group('QuantityAndUnitEngine', () {
    const engine = QuantityAndUnitEngine();

    test('resuelve unidad base con cantidad entera', () {
      final result = engine.resolve(
        const QuantityAndUnitInput(
          productCode: 'PR001',
          unitCode: 'PZ',
          capturedUnitQuantity: 5,
          capturedPieces: 0,
          multiplier: 1,
          isBaseUnit: true,
          piecesPerUnit: 24,
          minimumSaleUnit: 1,
        ),
      );

      expect(result.status, QuantityAndUnitStatus.resolved);
      expect(result.quantity!.baseUnitQuantity, 5);
      expect(result.quantity!.unitTotalQuantity, 5);
      expect(result.quantity!.saleUnitQuantity, 5);
      expect(result.quantity!.effectiveQuantity, 5);
    });

    test('resuelve unidad no base con multiplo', () {
      final result = engine.resolve(
        const QuantityAndUnitInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          capturedUnitQuantity: 2,
          capturedPieces: 0,
          multiplier: 24,
          isBaseUnit: false,
          piecesPerUnit: 24,
          minimumSaleUnit: 1,
        ),
      );

      expect(result.status, QuantityAndUnitStatus.resolved);
      expect(result.quantity!.baseUnitQuantity, 48);
      expect(result.quantity!.unitTotalQuantity, 48);
      expect(result.quantity!.saleUnitQuantity, 2);
      expect(result.quantity!.effectiveQuantity, 48);
    });

    test('resuelve unidad base con piezas', () {
      final result = engine.resolve(
        const QuantityAndUnitInput(
          productCode: 'PR001',
          unitCode: 'PZ',
          capturedUnitQuantity: 1,
          capturedPieces: 6,
          multiplier: 1,
          isBaseUnit: true,
          piecesPerUnit: 24,
          minimumSaleUnit: 1,
        ),
      );

      expect(result.status, QuantityAndUnitStatus.resolved);
      expect(result.quantity!.baseUnitQuantity, 1);
      expect(result.quantity!.unitTotalQuantity, 1);
      expect(result.quantity!.effectiveQuantity, 1.25);
    });

    test('convierte piezas mediante PRODUC_PZAXUND', () {
      final result = engine.resolve(
        const QuantityAndUnitInput(
          productCode: 'PR001',
          unitCode: 'PZ',
          capturedUnitQuantity: 3,
          capturedPieces: 12,
          multiplier: 1,
          isBaseUnit: true,
          piecesPerUnit: 24,
          minimumSaleUnit: 1,
        ),
      );

      expect(result.status, QuantityAndUnitStatus.resolved);
      expect(result.quantity!.effectiveQuantity, 3.5);
      expect(result.quantity!.piecesPerUnit, 24);
    });

    test('rechaza piezas en unidad no base', () {
      final result = engine.resolve(
        const QuantityAndUnitInput(
          productCode: 'PR001',
          unitCode: 'CJ',
          capturedUnitQuantity: 1,
          capturedPieces: 1,
          multiplier: 24,
          isBaseUnit: false,
          piecesPerUnit: 24,
          minimumSaleUnit: 1,
        ),
      );

      expect(result.status, QuantityAndUnitStatus.invalidPiecesForNonBaseUnit);
      expect(result.quantity, isNull);
    });

    test('rechaza datos invalidos', () {
      final result = engine.resolve(
        const QuantityAndUnitInput(
          productCode: '',
          unitCode: 'PZ',
          capturedUnitQuantity: 1,
          capturedPieces: 0,
          multiplier: 1,
          isBaseUnit: true,
          piecesPerUnit: 24,
          minimumSaleUnit: 1,
        ),
      );

      expect(result.status, QuantityAndUnitStatus.invalidInput);
      expect(result.quantity, isNull);
    });

    test('marca peso fraccion como no soportado en esta fase', () {
      final result = engine.resolve(
        const QuantityAndUnitInput(
          productCode: 'PR001',
          unitCode: 'KG',
          capturedUnitQuantity: 1,
          capturedPieces: 0,
          multiplier: 1,
          isBaseUnit: true,
          piecesPerUnit: 24,
          minimumSaleUnit: 1,
          usesWeightOrFractionRule: true,
        ),
      );

      expect(result.status, QuantityAndUnitStatus.unsupportedFractionRule);
      expect(result.quantity, isNull);
    });
  });
}
