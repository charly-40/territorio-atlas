import '../models/order_capture.dart';
import 'commercial_context_resolver.dart';
import 'commercial_data_access.dart';

class TaxCalculator {
  const TaxCalculator();

  num calculateLineTax(CalculatedOrderLine line) {
    final iva = _number(line.draftLine.productFields['PRODUC_IVA']) ?? 0;
    if (iva <= 0) return 0;

    final netTotal = line.netTotal;
    if (netTotal <= 0) return 0;

    if (line.price.priceIncludesTaxes) {
      final amountWithoutTax = netTotal / (1 + iva);
      return _roundFour(netTotal - amountWithoutTax);
    }

    return _roundFour(netTotal * iva);
  }

  TaxState calculate({
    required CommercialContext context,
    required List<CalculatedOrderLine> lines,
  }) {
    final totalTax = lines.fold<num>(0, (total, line) => total + line.taxTotal);

    return TaxState(
      sourceTaxes: List<CommercialTaxRecord>.unmodifiable(context.taxes),
      totalTax: _roundFour(totalTax),
      notes: context.taxes.isEmpty
          ? const ['[NO CONFIRMADO] Cliente sin impuestos leidos.']
          : const [
              '[NO CONFIRMADO] Impuestos leidos desde CTE_IMPUESTO, sin regla fiscal por producto confirmada.',
            ],
    );
  }

  num? _number(Object? value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '');
  }

  num _roundFour(num value) {
    return (value * 10000).round() / 10000;
  }
}
