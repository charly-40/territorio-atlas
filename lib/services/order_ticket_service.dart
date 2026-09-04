import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/order_capture.dart';
import 'order_persistence_gateway.dart';

class OrderTicketService {
  static const MethodChannel _printChannel = MethodChannel(
    'tracker_osm/order_print',
  );

  Future<File> createTicketPdf({
    required PersistedOrderReference reference,
    required CalculatedOrder order,
    required Map<String, dynamic> client,
    required String deliveryObservation,
  }) async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/ticket_${reference.orderSeries}_${reference.orderFolio}.pdf',
    );
    final logoBytes = await rootBundle.load('assets/app_icon.png');
    final logo = pw.MemoryImage(logoBytes.buffer.asUint8List());
    final observation = deliveryObservation.trim();
    final estimatedObservationLines = observation.isEmpty
        ? 0
        : (observation.length / 38).ceil();
    final pageHeight =
        430.0 + (order.lines.length * 31.0) + (estimatedObservationLines * 11.0);
    final document = pw.Document();

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(226.77, pageHeight),
        margin: const pw.EdgeInsets.fromLTRB(10, 10, 10, 10),
        build: (_) => _ticketBody(
          logo: logo,
          reference: reference,
          order: order,
          client: client,
          deliveryObservation: observation,
        ),
      ),
    );

    await file.writeAsBytes(await document.save(), flush: true);
    return file;
  }

  Future<void> printTicket(File file, {required String jobName}) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'La impresion directa solo esta disponible en Android.',
      );
    }

    final result = await _printChannel.invokeMapMethod<String, String>(
      'printPdf',
      {
        'path': file.path,
        'jobName': jobName,
      },
    );
    if (result?['status'] != 'launched') {
      throw Exception(result?['message'] ?? 'No se pudo iniciar la impresion.');
    }
  }

  pw.Widget _ticketBody({
    required pw.ImageProvider logo,
    required PersistedOrderReference reference,
    required CalculatedOrder order,
    required Map<String, dynamic> client,
    required String deliveryObservation,
  }) {
    final header = order.draft.header;
    final totals = order.totals;
    final totalUnits = order.lines.fold<num>(
      0,
      (sum, line) => sum + line.draftLine.unitQuantity,
    );
    final totalPieces = order.lines.fold<int>(
      0,
      (sum, line) => sum + line.draftLine.pieceQuantity,
    );

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Image(logo, width: 44, height: 44),
            pw.SizedBox(width: 7),
            pw.Expanded(
              child: pw.Text(
                'Territorio\nAtlas',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Expanded(
              child: pw.Text(
                'EMBOTELLADORA MEXICANA SA DE CV\n'
                'RFC: EME800507TB3\n'
                'EJE ORIENTE PONIENTE MZA 5\n'
                'ZONA INDUSTRIAL TIZAYUCA, C.P. 43800\n'
                'TIZAYUCA, HIDALGO',
                style: const pw.TextStyle(fontSize: 7),
              ),
            ),
          ],
        ),
        _separator(),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _line('Fecha', _dateTime(header.openedAt)),
                  _line('Bodega', 'Tizayuca'),
                  _line('Ruta', header.route?.toString() ?? ''),
                ],
              ),
            ),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _line('Empleado', ''),
                  _line('Operacion', 'PREVENTA'),
                  _line('Entrega', _date(header.deliveryDate)),
                ],
              ),
            ),
          ],
        ),
        _separator(),
        _title('CLIENTE'),
        pw.SizedBox(height: 4),
        pw.Text(
          '${header.clientCode}   ${_text(client['business_name'])}',
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(_clientAddress(client), style: const pw.TextStyle(fontSize: 8)),
        _separator(),
        _title('PRODUCTOS'),
        pw.SizedBox(height: 5),
        _productHeader(),
        ...order.lines.map(_productLine),
        _separator(),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(width: 0.6),
            borderRadius: pw.BorderRadius.circular(3),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                child: _totalBlock(
                  'TOTAL UNIDADES',
                  '${_qty(totalUnits)} CAJ / $totalPieces PZA',
                ),
              ),
              pw.Container(width: 0.5, height: 28, color: PdfColors.black),
              pw.Expanded(
                child: _totalBlock('TOTAL DEL PEDIDO', _money(totals.total)),
              ),
            ],
          ),
        ),
        if (deliveryObservation.isNotEmpty) ...[
          _separator(),
          _title('OBSERVACIONES'),
          pw.SizedBox(height: 4),
          pw.Text(
            deliveryObservation,
            style: const pw.TextStyle(fontSize: 8),
            textAlign: pw.TextAlign.left,
          ),
        ],
        _separator(),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: _footer('QUEJAS / SUGERENCIAS', 'TEL: (55) 5889 4200'),
            ),
            pw.Expanded(
              child: _footer('NOTA DE VENTA', 'CI_NOTAVENTA NotVtaCIRSA'),
            ),
          ],
        ),
        _separator(),
        pw.Container(
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.symmetric(vertical: 8),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
          child: pw.Text(
            'FIRMA / SELLO DEL CLIENTE',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ),
        pw.SizedBox(height: 6),
        _center('Pedido ${reference.orderSeries}-${reference.orderFolio}'),
      ],
    );
  }

  pw.Widget _productHeader() {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 3),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(width: 0.4)),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(width: 27, child: _headerText('CODIGO')),
          pw.Expanded(flex: 3, child: _headerText('DESCRIPCION')),
          pw.Expanded(child: _headerText('CANT.')),
          pw.Expanded(child: _headerText('P.UNIT.')),
          pw.Expanded(child: _headerText('IMPORTE')),
        ],
      ),
    );
  }

  pw.Widget _productLine(CalculatedOrderLine line) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(width: 0.2)),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(width: 27, child: _cell(line.draftLine.productCode)),
          pw.Expanded(flex: 3, child: _cell(line.draftLine.productName)),
          pw.Expanded(
            child: _cell(
              '${_qty(line.draftLine.unitQuantity)} / ${line.draftLine.pieceQuantity}',
            ),
          ),
          pw.Expanded(child: _cell(_money(line.price.listPrice))),
          pw.Expanded(child: _cell(_money(line.netTotal))),
        ],
      ),
    );
  }

  pw.Widget _line(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.Text(
        '$label:\n$value',
        style: const pw.TextStyle(fontSize: 8),
      ),
    );
  }

  pw.Widget _totalBlock(String label, String value) {
    return pw.Column(
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          value,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }

  pw.Widget _footer(String title, String detail) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 3),
        pw.Text(detail, style: const pw.TextStyle(fontSize: 8)),
      ],
    );
  }

  pw.Widget _separator() {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 7),
      child: pw.Text(
        '------------------------------------------------',
        style: const pw.TextStyle(fontSize: 7),
      ),
    );
  }

  pw.Widget _title(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
    );
  }

  pw.Widget _headerText(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(fontSize: 6, fontWeight: pw.FontWeight.bold),
    );
  }

  pw.Widget _cell(String text) {
    return pw.Text(text, style: const pw.TextStyle(fontSize: 7));
  }

  pw.Widget _center(String text) {
    return pw.Center(
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: const pw.TextStyle(fontSize: 8),
      ),
    );
  }

  String _clientAddress(Map<String, dynamic> client) {
    for (final key in ['address', 'street', 'business_address']) {
      final value = _text(client[key]);
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  String _date(DateTime value) {
    return value.toIso8601String().substring(0, 10);
  }

  String _dateTime(DateTime value) {
    return value.toIso8601String().replaceFirst('T', ' ').substring(0, 19);
  }

  String _money(num value) {
    return '\$${value.toStringAsFixed(2)}';
  }

  String _qty(num value) {
    if (value == value.truncateToDouble()) return value.toStringAsFixed(0);
    return value.toString();
  }

  String _text(Object? value) {
    return value?.toString().trim() ?? '';
  }
}
