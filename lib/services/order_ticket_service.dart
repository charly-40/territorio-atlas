import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/order_capture.dart';
import '../models/order_ticket.dart';

enum TicketPrintResult { completed, cancelled }

class OrderTicketService {
  static const MethodChannel _printChannel = MethodChannel(
    'tracker_osm/order_print',
  );

  Future<File> createTicketPdf({
    required OrderTicketData ticket,
  }) async {
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/ticket_${ticket.reference.orderSeries}_${ticket.reference.orderFolio}.pdf',
    );
    final logoBytes = await rootBundle.load('assets/app_icon.png');
    final logo = pw.MemoryImage(logoBytes.buffer.asUint8List());
    final observation = ticket.deliveryObservation.trim();
    final estimatedObservationLines = observation.isEmpty
        ? 0
        : (observation.length / 38).ceil();
    final pageHeight =
        430.0 +
        (ticket.order.lines.length * 31.0) +
        (estimatedObservationLines * 11.0);
    final document = pw.Document();

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(226.77, pageHeight),
        margin: const pw.EdgeInsets.fromLTRB(10, 10, 10, 10),
        build: (_) => _ticketBody(
          logo: logo,
          ticket: ticket,
        ),
      ),
    );

    await file.writeAsBytes(await document.save(), flush: true);
    return file;
  }

  Future<TicketPrintResult> printTicket(
    File file, {
    required String jobName,
  }) async {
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
    switch (result?['status']) {
      case 'completed':
        return TicketPrintResult.completed;
      case 'cancelled':
        return TicketPrintResult.cancelled;
      default:
        throw Exception(
          result?['message'] ?? 'No se pudo completar la impresion.',
        );
    }
  }

  pw.Widget _ticketBody({
    required pw.ImageProvider logo,
    required OrderTicketData ticket,
  }) {
    final order = ticket.order;
    final totals = ticket.order.totals;
    final totalUnits = ticket.order.lines.fold<num>(
      0,
      (sum, line) => sum + line.draftLine.unitQuantity,
    );
    final totalPieces = ticket.order.lines.fold<int>(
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
                '${ticket.companyName}\n'
                'RFC: ${ticket.companyRfc}\n'
                '${ticket.companyAddress}',
                style: const pw.TextStyle(fontSize: 7),
              ),
            ),
          ],
        ),
        _separator(),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: _line('Fecha de preventa', ticket.presaleDate)),
            pw.Expanded(child: _line('Empleado', ticket.employeeName)),
            pw.Expanded(child: _line('Fecha de entrega', ticket.deliveryDate)),
            pw.Expanded(child: _line('Ruta', ticket.routeCode)),
          ],
        ),
        _separator(),
        _title('CLIENTE'),
        pw.SizedBox(height: 4),
        pw.Text(
          '${ticket.clientCode}   ${ticket.businessName}',
          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        if (ticket.clientName.isNotEmpty)
          pw.Text(
            'Nombre: ${ticket.clientName}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        if (ticket.clientAddress.isNotEmpty)
          pw.Text(
            'Domicilio: ${ticket.clientAddress}',
            style: const pw.TextStyle(fontSize: 8),
          ),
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
        if (ticket.deliveryObservation.isNotEmpty) ...[
          _separator(),
          _title('OBSERVACIONES DE ENTREGA'),
          pw.SizedBox(height: 4),
          pw.Text(
            ticket.deliveryObservation,
            style: const pw.TextStyle(fontSize: 8),
            textAlign: pw.TextAlign.left,
          ),
        ],
        _separator(),
        _footer(
          'Quejas o aclaraciones:',
          OrderTicketData.complaintPhoneDisplay,
        ),
        pw.SizedBox(height: 5),
        _center('Gracias por su preferencia'),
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
        _center(
          'Pedido ${ticket.reference.orderSeries}-${ticket.reference.orderFolio}',
        ),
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

  String _money(num value) {
    return '\$${value.toStringAsFixed(2)}';
  }

  String _qty(num value) {
    if (value == value.truncateToDouble()) return value.toStringAsFixed(0);
    return value.toString();
  }
}
