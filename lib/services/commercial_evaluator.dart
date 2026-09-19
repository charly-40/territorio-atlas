import '../models/order_capture.dart';
import 'combo_engine.dart';
import 'commercial_context_resolver.dart';
import 'commercial_data_access.dart';
import 'discount_engine.dart';
import 'price_engine.dart';
import 'quantity_and_unit_engine.dart';
import 'tax_calculator.dart';

class CommercialEvaluationException implements Exception {
  final List<String> messages;

  const CommercialEvaluationException(this.messages);

  @override
  String toString() => messages.join('\n');
}

class CommercialEvaluator {
  final QuantityAndUnitEngine _quantityEngine;
  final PriceEngine _priceEngine;
  final ComboEngine _comboEngine;
  final DiscountEngine _discountEngine;
  final TaxCalculator _taxCalculator;

  CommercialEvaluator(
    CommercialDataReader dataAccess, {
    QuantityAndUnitEngine quantityEngine = const QuantityAndUnitEngine(),
    TaxCalculator taxCalculator = const TaxCalculator(),
  }) : _quantityEngine = quantityEngine,
       _priceEngine = PriceEngine(dataAccess),
       _comboEngine = ComboEngine(dataAccess),
       _discountEngine = DiscountEngine(dataAccess),
       _taxCalculator = taxCalculator;

  Future<CalculatedOrder> evaluate({
    required OrderDraft draft,
    required CommercialContext context,
  }) async {
    final messages = <String>[];
    final calculatedLines = <CalculatedOrderLine>[];
    final deliveryDate = _dateOnly(draft.header.deliveryDate);
    final combos = await _comboEngine.evaluate(context: context, draft: draft);
    final comboBlockingFolios = combos.blockingErrors
        .map((error) => error.folio)
        .toSet();
    messages.addAll(combos.blockingErrors.map((error) => error.message));

    for (var index = 0; index < draft.lines.length; index++) {
      final line = draft.lines[index];
      final quantityResult = _quantityEngine.resolve(
        QuantityAndUnitInput(
          productCode: line.baseProductCode,
          unitCode: line.unitCode,
          capturedUnitQuantity: line.unitQuantity,
          capturedPieces: line.pieceQuantity,
          multiplier: line.multiplier,
          isBaseUnit: line.isBaseUnit,
          piecesPerUnit: line.piecesPerUnit,
          minimumSaleUnit: line.minimumSaleUnit,
        ),
      );

      if (!quantityResult.isResolved || quantityResult.quantity == null) {
        messages.add(
          '${line.productCode}: ${quantityResult.failureReason ?? quantityResult.status.name}',
        );
        continue;
      }

      final priceResult = await _priceEngine.resolve(
        PriceEngineInput(
          productCode: line.baseProductCode,
          unitCode: line.unitCode,
          priceListCode: draft.header.priceListCode ?? '',
          deliveryDate: deliveryDate,
        ),
      );

      if (!priceResult.isResolved || priceResult.price == null) {
        messages.add(
          '${line.productCode}: ${priceResult.failureReason ?? priceResult.status.name}',
        );
        continue;
      }

      final quantity = quantityResult.quantity!;
      final price = priceResult.price!;
      final comboApplication = combos.applicationFor(line);
      if (line.comboFolio != null &&
          comboApplication == null &&
          !comboBlockingFolios.contains(line.normalizedComboFolio)) {
        messages.add(
          '${line.productCode}: ${combos.invalidReasonFor(line.comboFolio) ?? 'Folio de combo no aplicable.'}',
        );
      }
      final effectiveUnitPrice =
          comboApplication?.effectiveUnitPrice ?? price.listPrice;
      final grossTotal = quantity.effectiveQuantity * effectiveUnitPrice;

      calculatedLines.add(
        CalculatedOrderLine(
          rowNumber: index + 1,
          draftLine: line,
          quantity: quantity,
          price: price,
          grossTotal: grossTotal,
          discountTotal: 0,
          taxTotal: 0,
          netTotal: grossTotal,
          comboFolio: comboApplication?.folio,
          comboTimes: comboApplication?.comboTimes ?? 0,
          comboConfiguredUnitQuantity:
              comboApplication?.configuredUnitQuantity,
          saleType: 'V',
        ),
      );
    }

    final taxedLines = calculatedLines
        .map(
          (line) => CalculatedOrderLine(
            rowNumber: line.rowNumber,
            draftLine: line.draftLine,
            quantity: line.quantity,
            price: line.price,
            grossTotal: line.grossTotal,
            discountTotal: line.discountTotal,
            taxTotal: _taxCalculator.calculateLineTax(line),
            netTotal: line.netTotal,
            comboFolio: line.comboFolio,
            comboTimes: line.comboTimes,
            comboConfiguredUnitQuantity: line.comboConfiguredUnitQuantity,
            saleType: line.saleType,
          ),
        )
        .toList(growable: false);

    final discounts = await _discountEngine.evaluate(
      context: context,
      draft: draft,
    );
    final promotions = await _discountEngine.evaluatePromotions(
      context: context,
      draft: draft,
    );
    final taxes = _taxCalculator.calculate(context: context, lines: taxedLines);
    final subtotal = taxedLines.fold<num>(
      0,
      (total, line) => total + _summarySubtotal(line),
    );
    final totalDiscount = taxedLines.fold<num>(
      0,
      (total, line) => total + line.discountTotal,
    );
    final totalTax = taxes.totalTax;

    return CalculatedOrder(
      draft: draft,
      commercialState: CommercialState(
        context: context,
        discounts: discounts,
        promotions: promotions,
        combos: combos,
        taxes: taxes,
      ),
      lines: List<CalculatedOrderLine>.unmodifiable(taxedLines),
      totals: OrderTotals(
        subtotal: subtotal,
        discounts: totalDiscount,
        taxes: totalTax,
        total: subtotal - totalDiscount + totalTax,
        totalLines: calculatedLines.length,
      ),
      validationMessages: List<String>.unmodifiable(messages),
    );
  }

  String _dateOnly(DateTime date) {
    return date.toIso8601String().substring(0, 10);
  }

  num _summarySubtotal(CalculatedOrderLine line) {
    if (line.price.priceIncludesTaxes) {
      return line.netTotal - line.taxTotal;
    }
    return line.netTotal;
  }
}
