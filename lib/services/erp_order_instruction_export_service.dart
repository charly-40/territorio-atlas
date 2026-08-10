import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../export/export_helper.dart';

enum ErpOrderInstructionFormat {
  pdf('PDF', 'pdf'),
  docx('DOCX', 'docx'),
  xlsx('XLSX', 'xlsx');

  const ErpOrderInstructionFormat(this.label, this.extension);

  final String label;
  final String extension;
}

class ErpOrderInstructionExportService {
  static const brandName = 'TERRITORIO ATLAS';
  static const reportTitle =
      'Instructivo Oficial de Reordenamiento de Clientes FROG';
  static const _excelReportTitle =
      '\u{1F4C4} Instructivo Oficial de Reordenamiento de Clientes FROG';
  static const _logoAsset = 'assets/app_icon.png';
  static const _footer =
      'Documento generado automaticamente por Territorio Atlas.\n\n'
      'Este instructivo esta disenado para facilitar la actualizacion del '
      "orden de clientes dentro de FROG. Utilice el campo 'ID FROG' para "
      "localizar cada cliente y capture el valor indicado en 'Nuevo Orden FROG'.";
  static const _pdfFooterLine1 =
      'Documento generado automáticamente por Territorio Atlas.';
  static const _pdfFooterLine2 =
      'Este instructivo está diseñado para facilitar la actualización del orden de clientes dentro de FROG.';

  Future<File> generateAndShare({
    required List<Map<String, dynamic>> clients,
    required ErpOrderInstructionFormat format,
    required int route,
    required int frequency,
  }) async {
    final file = await generate(
      clients: clients,
      format: format,
      route: route,
      frequency: frequency,
    );

    await Share.shareXFiles([XFile(file.path)], text: reportTitle);
    return file;
  }

  Future<File> generate({
    required List<Map<String, dynamic>> clients,
    required ErpOrderInstructionFormat format,
    required int route,
    required int frequency,
  }) async {
    final rows = _instructionRows(clients);
    final dir = await ExportHelper.getExportDir();
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File(
      '${dir.path}/instructivo_reordenamiento_frog_$stamp.${format.extension}',
    );

    switch (format) {
      case ErpOrderInstructionFormat.pdf:
        return file.writeAsBytes(
          await _buildPdf(rows, route: route, frequency: frequency),
        );
      case ErpOrderInstructionFormat.docx:
        return file.writeAsBytes(
          await _buildDocx(rows, route: route, frequency: frequency),
        );
      case ErpOrderInstructionFormat.xlsx:
        return file.writeAsBytes(
          _buildXlsx(rows, route: route, frequency: frequency),
        );
    }
  }

  List<_InstructionRow> _instructionRows(List<Map<String, dynamic>> clients) {
    final rows = clients.map(_InstructionRow.fromClient).toList();
    rows.sort((a, b) {
      final numericIdA = int.tryParse(a.frogId);
      final numericIdB = int.tryParse(b.frogId);
      if (numericIdA != null && numericIdB != null) {
        return numericIdA.compareTo(numericIdB);
      }
      return a.frogId.compareTo(b.frogId);
    });
    return rows;
  }

  List<int> _buildXlsx(
    List<_InstructionRow> rows, {
    required int route,
    required int frequency,
  }) {
    final excel = Excel.createExcel();
    final sheet = excel['Instructivo FROG'];
    excel.setDefaultSheet('Instructivo FROG');

    final border = Border(
      borderStyle: BorderStyle.Thin,
      borderColorHex: 'FF94A3B8',
    );
    final headerStyle = CellStyle(
      bold: true,
      fontSize: 12,
      backgroundColorHex: 'FFD9EAF7',
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      textWrapping: TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final centeredStyle = CellStyle(
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
      textWrapping: TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final leftStyle = CellStyle(
      fontSize: 11,
      horizontalAlign: HorizontalAlign.Left,
      verticalAlign: VerticalAlign.Center,
      textWrapping: TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final alternateLeftStyle = leftStyle.copyWith(
      backgroundColorHexVal: 'FFF8FAFC',
    );
    final alternateCenteredStyle = centeredStyle.copyWith(
      backgroundColorHexVal: 'FFF8FAFC',
    );

    sheet.setColWidth(0, 18);
    sheet.setColWidth(1, 58);
    sheet.setColWidth(2, 24);
    for (var col = 0; col <= 2; col++) {
      sheet.setColAutoFit(col);
    }

    _mergeXlsx(excel, 'Instructivo FROG', 'A1:C1', brandName);
    _styleXlsxCell(
      sheet,
      'A1',
      CellStyle(
        bold: true,
        fontSize: 16,
        fontColorHex: 'FF111827',
        backgroundColorHex: 'FFF8FAFC',
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      ),
    );

    _mergeXlsx(excel, 'Instructivo FROG', 'A2:C3', _excelReportTitle);
    _styleXlsxCell(
      sheet,
      'A2',
      CellStyle(
        bold: true,
        fontSize: 16,
        fontColorHex: 'FF0F172A',
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
        textWrapping: TextWrapping.WrapText,
      ),
    );

    _mergeXlsx(excel, 'Instructivo FROG', 'A4:C4', 'Ruta: $route');
    _mergeXlsx(excel, 'Instructivo FROG', 'A5:C5', 'Frecuencia: $frequency');
    _mergeXlsx(
      excel,
      'Instructivo FROG',
      'A6:C6',
      'Total de clientes: ${rows.length}',
    );
    _mergeXlsx(
      excel,
      'Instructivo FROG',
      'A7:C7',
      'Generado: ${_displayDate()}',
    );
    for (final cell in ['A4', 'A5', 'A6', 'A7']) {
      _styleXlsxCell(
        sheet,
        cell,
        CellStyle(
          bold: true,
          fontSize: 10,
          backgroundColorHex: 'FFF8FAFC',
          horizontalAlign: HorizontalAlign.Left,
          verticalAlign: VerticalAlign.Center,
          textWrapping: TextWrapping.WrapText,
        ),
      );
    }

    _setXlsxCell(sheet, 'A8', 'ID FROG');
    _setXlsxCell(sheet, 'B8', 'Cliente');
    _setXlsxCell(sheet, 'C8', 'Nuevo Orden FROG');
    for (final cell in ['A8', 'B8', 'C8']) {
      _styleXlsxCell(sheet, cell, headerStyle);
    }

    for (var i = 0; i < rows.length; i++) {
      final rowNumber = i + 9;
      final row = rows[i];
      final isAlternate = i.isOdd;
      _setXlsxCell(sheet, 'A$rowNumber', row.frogId);
      _setXlsxCell(sheet, 'B$rowNumber', row.clientName);
      _setXlsxCell(sheet, 'C$rowNumber', row.newOrder);
      _styleXlsxCell(
        sheet,
        'A$rowNumber',
        isAlternate ? alternateCenteredStyle : centeredStyle,
      );
      _styleXlsxCell(
        sheet,
        'B$rowNumber',
        isAlternate ? alternateLeftStyle : leftStyle,
      );
      _styleXlsxCell(
        sheet,
        'C$rowNumber',
        isAlternate ? alternateCenteredStyle : centeredStyle,
      );
    }

    final footerRow = rows.length + 11;
    _mergeXlsx(
      excel,
      'Instructivo FROG',
      'A$footerRow:C${footerRow + 2}',
      _footer,
    );
    _styleXlsxCell(
      sheet,
      'A$footerRow',
      CellStyle(
        fontSize: 10,
        fontColorHex: 'FF666666',
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
        textWrapping: TextWrapping.WrapText,
      ),
    );

    return excel.encode()!;
  }

  void _mergeXlsx(Excel excel, String sheetName, String range, Object value) {
    final parts = range.split(':');
    excel.merge(
      sheetName,
      CellIndex.indexByString(parts.first),
      CellIndex.indexByString(parts.last),
      customValue: value,
    );
  }

  void _setXlsxCell(Sheet sheet, String cell, Object value) {
    sheet.cell(CellIndex.indexByString(cell)).value = value;
  }

  void _styleXlsxCell(Sheet sheet, String cell, CellStyle style) {
    sheet.cell(CellIndex.indexByString(cell)).cellStyle = style;
  }

  Future<List<int>> _buildDocx(
    List<_InstructionRow> rows, {
    required int route,
    required int frequency,
  }) async {
    final logoBytes = (await rootBundle.load(_logoAsset)).buffer.asUint8List();
    final documentXml = _wordDocumentXml(
      rows,
      route: route,
      frequency: frequency,
    );
    final contentTypes = utf8.encode(_contentTypesXml());
    final rels = utf8.encode(_relsXml());
    final documentRels = utf8.encode(_documentRelsXml());
    final document = utf8.encode(documentXml);

    final archive = Archive()
      ..addFile(
        ArchiveFile('[Content_Types].xml', contentTypes.length, contentTypes),
      )
      ..addFile(ArchiveFile('_rels/.rels', rels.length, rels))
      ..addFile(
        ArchiveFile(
          'word/_rels/document.xml.rels',
          documentRels.length,
          documentRels,
        ),
      )
      ..addFile(ArchiveFile('word/document.xml', document.length, document))
      ..addFile(
        ArchiveFile('word/media/atlas_logo.png', logoBytes.length, logoBytes),
      );

    return ZipEncoder().encode(archive)!;
  }

  String _wordDocumentXml(
    List<_InstructionRow> rows, {
    required int route,
    required int frequency,
  }) {
    final buffer = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">',
      )
      ..write('<w:body>');

    _writeHeaderTable(buffer, rows.length, route: route, frequency: frequency);
    _writeSpacer(buffer, 90);
    _writeMainTable(buffer, rows);
    _writeSpacer(buffer, 140);
    _writeParagraph(buffer, _footer, size: 18, color: '666666');
    buffer.write(
      '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/>'
      '<w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720" '
      'w:header="720" w:footer="720" w:gutter="0"/></w:sectPr>',
    );
    buffer.write('</w:body></w:document>');
    return buffer.toString();
  }

  void _writeHeaderTable(
    StringBuffer buffer,
    int totalClients, {
    required int route,
    required int frequency,
  }) {
    buffer.write(
      '<w:tbl><w:tblPr><w:tblW w:w="10800" w:type="dxa"/>'
      '<w:tblBorders>'
      '<w:top w:val="single" w:sz="8" w:space="0" w:color="1F2937"/>'
      '<w:left w:val="single" w:sz="8" w:space="0" w:color="1F2937"/>'
      '<w:bottom w:val="single" w:sz="8" w:space="0" w:color="1F2937"/>'
      '<w:right w:val="single" w:sz="8" w:space="0" w:color="1F2937"/>'
      '</w:tblBorders></w:tblPr><w:tblGrid>'
      '<w:gridCol w:w="1500"/><w:gridCol w:w="5700"/><w:gridCol w:w="3600"/>'
      '</w:tblGrid>',
    );

    buffer.write('<w:tr>');
    _writeCell(
      buffer,
      _imageRun(),
      width: 1500,
      rawXml: true,
      shading: 'F8FAFC',
    );
    _writeCell(
      buffer,
      brandName,
      width: 5700,
      bold: true,
      size: 30,
      color: '111827',
      shading: 'F8FAFC',
      verticalCenter: true,
    );
    _writeCell(
      buffer,
      'Ruta: $route\nFrecuencia: $frequency\n'
      'Total de clientes: $totalClients\n'
      'Generado: ${_displayDate()}',
      width: 3600,
      bold: true,
      size: 18,
      shading: 'E5EEF7',
      verticalCenter: true,
    );
    buffer.write('</w:tr>');

    buffer.write('<w:tr>');
    _writeCell(
      buffer,
      reportTitle,
      width: 10800,
      gridSpan: 3,
      bold: true,
      size: 36,
      color: '0F172A',
      shading: 'FFFFFF',
      center: true,
    );
    buffer.write('</w:tr></w:tbl>');
  }

  void _writeMainTable(StringBuffer buffer, List<_InstructionRow> rows) {
    buffer.write(
      '<w:tbl><w:tblPr><w:tblW w:w="10800" w:type="dxa"/>'
      '<w:tblBorders>'
      '<w:top w:val="single" w:sz="6" w:space="0" w:color="94A3B8"/>'
      '<w:left w:val="single" w:sz="6" w:space="0" w:color="94A3B8"/>'
      '<w:bottom w:val="single" w:sz="6" w:space="0" w:color="94A3B8"/>'
      '<w:right w:val="single" w:sz="6" w:space="0" w:color="94A3B8"/>'
      '<w:insideH w:val="single" w:sz="6" w:space="0" w:color="CBD5E1"/>'
      '<w:insideV w:val="single" w:sz="6" w:space="0" w:color="CBD5E1"/>'
      '</w:tblBorders></w:tblPr><w:tblGrid>'
      '<w:gridCol w:w="2100"/><w:gridCol w:w="6600"/><w:gridCol w:w="2100"/>'
      '</w:tblGrid>',
    );

    buffer.write('<w:tr>');
    _writeCell(
      buffer,
      'ID FROG',
      width: 2100,
      bold: true,
      center: true,
      shading: 'D9EAF7',
    );
    _writeCell(buffer, 'Cliente', width: 6600, bold: true, shading: 'D9EAF7');
    _writeCell(
      buffer,
      'Nuevo Orden FROG',
      width: 2100,
      bold: true,
      center: true,
      shading: 'D9EAF7',
    );
    buffer.write('</w:tr>');

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final shading = i.isEven ? 'FFFFFF' : 'F8FAFC';
      buffer.write('<w:tr>');
      _writeCell(
        buffer,
        row.frogId,
        width: 2100,
        center: true,
        shading: shading,
      );
      _writeCell(buffer, row.clientName, width: 6600, shading: shading);
      _writeCell(
        buffer,
        row.newOrder.toString(),
        width: 2100,
        center: true,
        shading: shading,
      );
      buffer.write('</w:tr>');
    }
    buffer.write('</w:tbl>');
  }

  void _writeCell(
    StringBuffer buffer,
    String content, {
    required int width,
    int? gridSpan,
    bool bold = false,
    bool center = false,
    bool rawXml = false,
    bool verticalCenter = false,
    int size = 22,
    String color = '111111',
    String shading = 'FFFFFF',
  }) {
    buffer.write('<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/>');
    if (gridSpan != null) buffer.write('<w:gridSpan w:val="$gridSpan"/>');
    if (verticalCenter) buffer.write('<w:vAlign w:val="center"/>');
    buffer.write('<w:shd w:fill="$shading"/></w:tcPr>');

    final lines = content.split('\n');
    for (final line in lines) {
      buffer.write('<w:p>');
      if (center) buffer.write('<w:pPr><w:jc w:val="center"/></w:pPr>');
      buffer.write('<w:r>');
      if (rawXml) {
        buffer.write(line);
      } else {
        buffer.write('<w:rPr><w:sz w:val="$size"/><w:color w:val="$color"/>');
        if (bold) buffer.write('<w:b/>');
        buffer.write('</w:rPr><w:t>${_xmlEscape(line)}</w:t>');
      }
      buffer.write('</w:r></w:p>');
    }
    buffer.write('</w:tc>');
  }

  void _writeParagraph(
    StringBuffer buffer,
    String text, {
    int size = 22,
    String color = '111111',
  }) {
    for (final line in text.split('\n')) {
      buffer
        ..write('<w:p><w:r><w:rPr><w:sz w:val="$size"/>')
        ..write('<w:color w:val="$color"/></w:rPr><w:t>')
        ..write(_xmlEscape(line))
        ..write('</w:t></w:r></w:p>');
    }
  }

  void _writeSpacer(StringBuffer buffer, int size) {
    buffer.write('<w:p><w:pPr><w:spacing w:after="$size"/></w:pPr></w:p>');
  }

  String _imageRun() {
    return '<w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="762000" cy="762000"/>'
        '<wp:docPr id="1" name="Territorio Atlas Logo"/>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic><pic:nvPicPr><pic:cNvPr id="0" name="atlas_logo.png"/>'
        '<pic:cNvPicPr/></pic:nvPicPr><pic:blipFill>'
        '<a:blip r:embed="rIdLogo"/><a:stretch><a:fillRect/></a:stretch>'
        '</pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/>'
        '<a:ext cx="762000" cy="762000"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
        '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing>';
  }

  String _contentTypesXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';
  }

  String _relsXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';
  }

  String _documentRelsXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdLogo" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/atlas_logo.png"/>'
        '</Relationships>';
  }

  Future<List<int>> _buildPdf(
    List<_InstructionRow> rows, {
    required int route,
    required int frequency,
  }) async {
    final logoBytes = (await rootBundle.load(_logoAsset)).buffer.asUint8List();
    final logo = pw.MemoryImage(logoBytes);
    final document = pw.Document();
    final generatedAt = _displayDate();

    document.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(36, 34, 36, 54),
          buildBackground: (_) => pw.Center(
            child: pw.Opacity(
              opacity: 0.07,
              child: pw.Image(
                logo,
                width: 260,
                height: 260,
                fit: pw.BoxFit.contain,
              ),
            ),
          ),
        ),
        header: (_) => _pdfHeader(
          logo: logo,
          route: route,
          frequency: frequency,
          totalClients: rows.length,
          generatedAt: generatedAt,
        ),
        footer: (context) => _pdfFooter(context),
        build: (_) => [_pdfInstructionTable(rows)],
      ),
    );

    return document.save();
  }

  pw.Widget _pdfHeader({
    required pw.ImageProvider logo,
    required int route,
    required int frequency,
    required int totalClients,
    required String generatedAt,
  }) {
    final borderColor = PdfColor.fromHex('#1F2937');
    final subtleBlue = PdfColor.fromHex('#E5EEF7');

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 16),
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColor.fromHex('#F8FAFC'),
        border: pw.Border.all(color: borderColor, width: 0.8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Container(
                width: 58,
                height: 58,
                padding: const pw.EdgeInsets.all(4),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(
                    color: PdfColor.fromHex('#94A3B8'),
                    width: 0.6,
                  ),
                ),
                child: pw.Image(logo, fit: pw.BoxFit.contain),
              ),
              pw.SizedBox(width: 14),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      brandName,
                      style: pw.TextStyle(
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#111827'),
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      _excelReportTitle,
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#0F172A'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: pw.BoxDecoration(
              color: subtleBlue,
              border: pw.Border.all(
                color: PdfColor.fromHex('#CBD5E1'),
                width: 0.5,
              ),
            ),
            child: pw.Wrap(
              spacing: 18,
              runSpacing: 4,
              children: [
                _pdfInfoText('Ruta: $route'),
                _pdfInfoText('Frecuencia: $frequency'),
                _pdfInfoText('Total de clientes: $totalClients'),
                _pdfInfoText('Generado: $generatedAt'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _pdfInfoText(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
    );
  }

  pw.Widget _pdfInstructionTable(List<_InstructionRow> rows) {
    final borderColor = PdfColor.fromHex('#94A3B8');
    final headerFill = PdfColor.fromHex('#D9EAF7');
    final alternateFill = PdfColor.fromHex('#F8FAFC');

    return pw.Table(
      border: pw.TableBorder.all(color: borderColor, width: 0.45),
      columnWidths: const {
        0: pw.FixedColumnWidth(86),
        1: pw.FlexColumnWidth(),
        2: pw.FixedColumnWidth(112),
      },
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: headerFill),
          children: [
            _pdfTableCell('ID FROG', bold: true, center: true),
            _pdfTableCell('Cliente', bold: true),
            _pdfTableCell('Nuevo Orden FROG', bold: true, center: true),
          ],
        ),
        for (var i = 0; i < rows.length; i++)
          pw.TableRow(
            decoration: pw.BoxDecoration(
              color: i.isOdd ? alternateFill : PdfColors.white,
            ),
            children: [
              _pdfTableCell(rows[i].frogId, center: true),
              _pdfTableCell(rows[i].clientName),
              _pdfTableCell(rows[i].newOrder.toString(), center: true),
            ],
          ),
      ],
    );
  }

  pw.Widget _pdfTableCell(
    String text, {
    bool bold = false,
    bool center = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: center ? pw.TextAlign.center : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: PdfColor.fromHex('#111827'),
        ),
      ),
    );
  }

  pw.Widget _pdfFooter(pw.Context context) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Divider(color: PdfColor.fromHex('#CBD5E1'), thickness: 0.5),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _pdfFooterLine1,
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    _pdfFooterLine2,
                    style: const pw.TextStyle(fontSize: 7),
                  ),
                ],
              ),
            ),
            pw.Text(
              'Página ${context.pageNumber} de ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8),
            ),
          ],
        ),
      ],
    );
  }

  String _displayDate() {
    return DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
  }

  String _xmlEscape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

class _InstructionRow {
  const _InstructionRow({
    required this.frogId,
    required this.clientName,
    required this.newOrder,
  });

  factory _InstructionRow.fromClient(Map<String, dynamic> client) {
    return _InstructionRow(
      frogId: _stringValue(
        client['external_id'],
        fallback: _stringValue(client['id']),
      ),
      clientName: _stringValue(client['business_name'], fallback: 'Sin nombre'),
      newOrder: _asInt(client['route_order']),
    );
  }

  final String frogId;
  final String clientName;
  final int newOrder;

  static int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  static String _stringValue(Object? value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }
}
