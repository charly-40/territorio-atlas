import 'package:flutter/material.dart';

import '../models/editable_order.dart';
import '../models/order_validation_result.dart';
import '../services/commercial_catalog_service.dart';

class EditableOrderPage extends StatelessWidget {
  final EditableOrder order;
  final OrderValidationResult? validationResult;
  final String title;

  const EditableOrderPage({
    super.key,
    required this.order,
    this.validationResult,
    this.title = 'Pedido editable experimental',
  });

  @override
  Widget build(BuildContext context) {
    final groups = _groupLines(order.lines);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _OrderTotal(order: order),
          const SizedBox(height: 12),
          ...groups.entries.map((entry) {
            return _OrderFamilySection(
              profileId: entry.key,
              lines: entry.value,
            );
          }),
          if (validationResult != null) ...[
            const SizedBox(height: 12),
            _ValidationSection(result: validationResult!),
          ],
        ],
      ),
    );
  }

  Map<String, List<EditableOrderLine>> _groupLines(
    List<EditableOrderLine> lines,
  ) {
    final grouped = <String, List<EditableOrderLine>>{};

    for (final line in lines) {
      grouped.putIfAbsent(line.profileId, () => []).add(line);
    }

    return grouped;
  }
}

class _OrderTotal extends StatelessWidget {
  final EditableOrder order;

  const _OrderTotal({required this.order});

  @override
  Widget build(BuildContext context) {
    final total = order.lines.fold<double>(
      0,
      (sum, line) => sum + _lineSubtotal(line),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.receipt_long),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${order.totalPieces} piezas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              '\$${total.toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderFamilySection extends StatelessWidget {
  final String profileId;
  final List<EditableOrderLine> lines;

  const _OrderFamilySection({required this.profileId, required this.lines});

  @override
  Widget build(BuildContext context) {
    final totalPieces = lines.fold<int>(
      0,
      (sum, line) => sum + line.quantityPieces,
    );
    final total = lines.fold<double>(
      0,
      (sum, line) => sum + _lineSubtotal(line),
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    profileId,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text('$totalPieces piezas'),
                const SizedBox(width: 12),
                Text('\$${total.toStringAsFixed(2)}'),
              ],
            ),
            const Divider(height: 20),
            ...lines.map((line) => _OrderLineTile(line: line)),
          ],
        ),
      ),
    );
  }
}

class _OrderLineTile extends StatelessWidget {
  final EditableOrderLine line;

  const _OrderLineTile({required this.line});

  @override
  Widget build(BuildContext context) {
    final product = CommercialCatalogService.instance.getProduct(
      line.productId,
    );
    final piecesPerBox = product?.piecesPerBox ?? line.unitSalePieces;
    final boxEquivalent = piecesPerBox <= 0
        ? 0.0
        : line.quantityPieces / piecesPerBox;
    final pricePerBox = product?.pricePerBox ?? 0;
    final pricePerPiece = piecesPerBox <= 0 ? 0.0 : pricePerBox / piecesPerBox;
    final subtotal = line.quantityPieces * pricePerPiece;
    final family = product?.family.isNotEmpty == true
        ? product!.family
        : line.profileId;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            line.productName,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              _Metric(label: 'Familia', value: family),
              _Metric(label: 'Piezas', value: '${line.quantityPieces}'),
              _Metric(label: 'Cajas', value: _formatNumber(boxEquivalent)),
              _Metric(
                label: 'Pieza',
                value: '\$${pricePerPiece.toStringAsFixed(2)}',
              ),
              _Metric(
                label: 'Caja',
                value: '\$${pricePerBox.toStringAsFixed(2)}',
              ),
              _Metric(
                label: 'Subtotal',
                value: '\$${subtotal.toStringAsFixed(2)}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ValidationSection extends StatelessWidget {
  final OrderValidationResult result;

  const _ValidationSection({required this.result});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.isValid ? 'Validacion correcta' : 'Validacion con errores',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            _IssueList(title: 'Errores', issues: result.errors),
            _IssueList(title: 'Advertencias', issues: result.warnings),
            _IssueList(title: 'Sugerencias', issues: result.suggestions),
          ],
        ),
      ),
    );
  }
}

class _IssueList extends StatelessWidget {
  final String title;
  final List<OrderValidationIssue> issues;

  const _IssueList({required this.title, required this.issues});

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          ...issues.map((issue) {
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(issue.affectedTarget),
              subtitle: Text(
                '${issue.description}\n'
                'Actual: ${issue.currentQuantityPieces} piezas · '
                'Requerido: ${issue.requiredQuantityPieces} piezas · '
                'Regla: ${issue.violatedRule}',
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;

  const _Metric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Text('$label: $value');
  }
}

double _lineSubtotal(EditableOrderLine line) {
  final product = CommercialCatalogService.instance.getProduct(line.productId);
  final piecesPerBox = product?.piecesPerBox ?? line.unitSalePieces;
  final pricePerBox = product?.pricePerBox ?? 0;

  if (piecesPerBox <= 0) {
    return 0;
  }

  return line.quantityPieces * (pricePerBox / piecesPerBox);
}

String _formatNumber(double value) {
  if (value == value.truncateToDouble()) {
    return value.toStringAsFixed(0);
  }

  return value.toStringAsFixed(2);
}
