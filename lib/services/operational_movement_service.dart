import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../db/change_log_repository.dart';
import '../services/operation_context_service.dart';

enum OperationalMovementScope { daily, weekly, monthly }

class OperationalMovementService {
  final ChangeLogRepository _repository;

  OperationalMovementService({ChangeLogRepository? repository})
    : _repository = repository ?? ChangeLogRepository();

  Future<OperationalMovementReport> buildReport({
    required OperationalMovementScope scope,
    bool? sent,
  }) async {
    final rawRows = await _repository.getErpSyncChanges(sent: sent);
    final period = _periodForScope(scope);
    final filtered = rawRows.where((row) {
      final created = DateTime.tryParse(row['created_at']?.toString() ?? '');
      if (created == null) return false;
      final day = DateTime(created.year, created.month, created.day);
      return !day.isBefore(period.start) && !day.isAfter(period.end);
    }).toList();

    final clients = _consolidateByExternalId(filtered);

    return OperationalMovementReport(
      scope: scope,
      sent: sent,
      periodStart: period.start,
      periodEnd: period.end,
      generatedAt: DateTime.now(),
      route: OperationContextService.activeRoute,
      frequency: OperationContextService.activeFrequency,
      clients: clients,
    );
  }

  Future<File> exportPdf(OperationalMovementReport report) async {
    final jarritosLogo = await _loadPdfImage('assets/logos/jarritos.png');
    final redColaLogo = await _loadPdfImage('assets/logos/redcola.png');
    final bytes = _OperationalMemoPdfBuilder(
      report,
      leftLogo: jarritosLogo,
      rightLogo: redColaLogo,
    ).build();
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/${report.fileName}.pdf');
    return file.writeAsBytes(bytes, flush: true);
  }

  Future<_PdfImageData> _loadPdfImage(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: 240,
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

    if (raw == null) {
      throw Exception('No se pudo leer el logo: $assetPath');
    }

    final rgba = raw.buffer.asUint8List();
    final rgb = Uint8List(image.width * image.height * 3);

    for (var source = 0, target = 0; source < rgba.length; source += 4) {
      final alpha = rgba[source + 3] / 255;
      rgb[target++] = (rgba[source] * alpha + 255 * (1 - alpha)).round();
      rgb[target++] = (rgba[source + 1] * alpha + 255 * (1 - alpha)).round();
      rgb[target++] = (rgba[source + 2] * alpha + 255 * (1 - alpha)).round();
    }

    final width = image.width;
    final height = image.height;
    image.dispose();

    return _PdfImageData(
      width: width,
      height: height,
      compressedRgb: zlib.encode(rgb),
    );
  }

  Future<void> markReportAsSent(OperationalMovementReport report) async {
    final ids = report.clients
        .expand((client) => client.changeIds)
        .toSet()
        .toList();
    await _repository.markChangesAsSent(ids);
  }

  List<OperationalClientMovement> _consolidateByExternalId(
    List<Map<String, dynamic>> rows,
  ) {
    final grouped = <String, _ClientAccumulator>{};

    for (final row in rows) {
      final changeType = row['change_type']?.toString() ?? '';
      if (_ignoredChangeTypes.contains(changeType)) continue;

      final joinedExternalId = row['external_id']?.toString().trim() ?? '';
      final deletedExternalId = changeType == 'delete_client'
          ? row['new_value']?.toString().trim() ?? ''
          : '';
      final rawExternalId = joinedExternalId.isNotEmpty
          ? joinedExternalId
          : deletedExternalId;
      final clientId = _asInt(row['client_id']);
      if (rawExternalId.isEmpty && clientId <= 0) continue;

      final groupKey = rawExternalId.isNotEmpty
          ? 'erp:$rawExternalId'
          : 'local:$clientId';
      final externalId = rawExternalId.isNotEmpty
          ? rawExternalId
          : 'SIN ID ERP (ID INTERNO $clientId)';

      final field = _fieldForChangeType(changeType);
      if (field == null) continue;

      final joinedBusinessName = row['business_name']?.toString().trim() ?? '';
      final deletedBusinessName = changeType == 'delete_client'
          ? row['old_value']?.toString().trim() ?? ''
          : '';
      final businessName = joinedBusinessName.isNotEmpty
          ? joinedBusinessName
          : deletedBusinessName;
      final entry = grouped.putIfAbsent(
        groupKey,
        () => _ClientAccumulator(
          externalId: externalId,
          businessName: businessName.isEmpty
              ? 'CLIENTE SIN NOMBRE'
              : businessName,
        ),
      );

      final createdAt =
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);

      entry.changeIds.add(_asInt(row['id']));
      entry.businessName = businessName.isEmpty
          ? entry.businessName
          : businessName;
      entry.addChange(
        field,
        before: row['old_value']?.toString() ?? '',
        after: row['new_value']?.toString() ?? '',
        createdAt: createdAt,
      );
    }

    final clients = grouped.values.map((entry) => entry.toMovement()).toList()
      ..sort(
        (a, b) => _externalIdSortKey(
          a.externalId,
        ).compareTo(_externalIdSortKey(b.externalId)),
      );

    return clients;
  }

  _OperationalPeriod _periodForScope(OperationalMovementScope scope) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    switch (scope) {
      case OperationalMovementScope.daily:
        return _OperationalPeriod(today, today);
      case OperationalMovementScope.weekly:
        final start = today.subtract(Duration(days: today.weekday - 1));
        return _OperationalPeriod(start, start.add(const Duration(days: 6)));
      case OperationalMovementScope.monthly:
        final start = DateTime(today.year, today.month);
        final end = DateTime(today.year, today.month + 1, 0);
        return _OperationalPeriod(start, end);
    }
  }

  OperationalMovementField? _fieldForChangeType(String type) {
    switch (type) {
      case 'name_changed':
        return OperationalMovementField.commercialName;
      case 'client_name_changed':
        return OperationalMovementField.clientName;
      case 'address_changed':
        return OperationalMovementField.address;
      case 'observations_changed':
        return OperationalMovementField.observations;
      case 'phone_changed':
        return OperationalMovementField.phone;
      case 'resources_changed':
        return OperationalMovementField.resources;
      case 'move_location':
        return OperationalMovementField.location;
      case 'route_changed':
        return OperationalMovementField.route;
      case 'frequency_changed':
        return OperationalMovementField.frequency;
      case 'create_client':
        return OperationalMovementField.createClient;
      case 'delete_client':
        return OperationalMovementField.deleteClient;
      default:
        return null;
    }
  }

  int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  int _externalIdSortKey(String externalId) {
    return int.tryParse(externalId) ?? 0x3fffffff;
  }

  static const _ignoredChangeTypes = {'order_changed'};
}

class OperationalMovementReport {
  final OperationalMovementScope scope;
  final bool? sent;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime generatedAt;
  final int? route;
  final int? frequency;
  final List<OperationalClientMovement> clients;

  OperationalMovementReport({
    required this.scope,
    required this.sent,
    required this.periodStart,
    required this.periodEnd,
    required this.generatedAt,
    required this.route,
    required this.frequency,
    required this.clients,
  });

  String get scopeLabel {
    switch (scope) {
      case OperationalMovementScope.daily:
        return 'Diario';
      case OperationalMovementScope.weekly:
        return 'Semanal';
      case OperationalMovementScope.monthly:
        return 'Mensual';
    }
  }

  String get periodLabel {
    final start = _date(periodStart);
    final end = _date(periodEnd);
    return start == end ? start : '$start al $end';
  }

  String get fileName {
    return 'instrucciones_crs_${scopeLabel.toLowerCase()}_${_date(periodStart)}';
  }

  static String _date(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }
}

class OperationalClientMovement {
  final String externalId;
  final String businessName;
  final List<OperationalFieldChange> changes;
  final List<int> changeIds;

  OperationalClientMovement({
    required this.externalId,
    required this.businessName,
    required this.changes,
    required this.changeIds,
  });
}

class OperationalFieldChange {
  final OperationalMovementField field;
  final String before;
  final String after;

  OperationalFieldChange({
    required this.field,
    required this.before,
    required this.after,
  });

  String get title {
    switch (field) {
      case OperationalMovementField.commercialName:
        return 'NOMBRE COMERCIAL';
      case OperationalMovementField.clientName:
        return 'NOMBRE DEL CLIENTE';
      case OperationalMovementField.address:
        return 'DIRECCION';
      case OperationalMovementField.observations:
        return 'OBSERVACION OPERATIVA';
      case OperationalMovementField.phone:
        return 'Telefono';
      case OperationalMovementField.resources:
        return 'RECURSOS';
      case OperationalMovementField.location:
        return 'UBICACION TERRITORIAL';
      case OperationalMovementField.route:
        return 'RUTA OPERATIVA';
      case OperationalMovementField.frequency:
        return 'FRECUENCIA OPERATIVA';
      case OperationalMovementField.createClient:
        return 'ALTA OPERATIVA';
      case OperationalMovementField.deleteClient:
        return 'BAJA OPERATIVA';
    }
  }

  List<String> get instructionLines {
    final lines = <String>[];
    final beforeValue = before.trim();
    final afterValue = after.trim();

    switch (field) {
      case OperationalMovementField.location:
        lines.add('Se corrigio la ubicacion territorial del cliente.');
        if (beforeValue.isNotEmpty) {
          lines.add('REGISTRO FROG ACTUAL: ${_formatCoordinates(beforeValue)}');
        }
        if (afterValue.isNotEmpty) {
          lines.add(
            'UBICACION REAL EN CAMPO: ${_formatCoordinates(afterValue)}',
          );
        }
        return lines;
      case OperationalMovementField.observations:
        if (afterValue.isNotEmpty) lines.add('ACTUAL: $afterValue');
        return lines;
      case OperationalMovementField.resources:
        lines.addAll(_resourceLines(beforeValue, afterValue));
        return lines;
      case OperationalMovementField.createClient:
        lines.add('Registrar cliente detectado en operacion territorial.');
        if (afterValue.isNotEmpty) lines.add('ACTUAL: $afterValue');
        return lines;
      case OperationalMovementField.deleteClient:
        lines.add('Retirar cliente del registro operativo en FROG.');
        if (beforeValue.isNotEmpty) lines.add('REGISTRO ACTUAL: $beforeValue');
        return lines;
      case OperationalMovementField.commercialName:
      case OperationalMovementField.clientName:
      case OperationalMovementField.address:
      case OperationalMovementField.phone:
      case OperationalMovementField.route:
      case OperationalMovementField.frequency:
        if (beforeValue.isNotEmpty) lines.add('ANTES: $beforeValue');
        if (afterValue.isNotEmpty) lines.add('ACTUAL: $afterValue');
        return lines;
    }
  }

  List<String> _resourceLines(String beforeValue, String afterValue) {
    final beforeSet = _resourceSet(beforeValue);
    final afterSet = _resourceSet(afterValue);
    final removed = beforeSet.difference(afterSet).toList()..sort();
    final added = afterSet.difference(beforeSet).toList()..sort();
    final lines = <String>[];

    if (removed.isNotEmpty) {
      lines.add('SE RETIRO: ${removed.join(', ')}.');
    }
    if (added.isNotEmpty) {
      lines.add('SE AGREGO: ${added.join(', ')}.');
    }
    if (lines.isEmpty && afterValue.isNotEmpty) {
      lines.add('ACTUAL: $afterValue');
    }
    return lines;
  }

  Set<String> _resourceSet(String raw) {
    if (raw.trim().isEmpty || raw.trim().toLowerCase() == 'sin recursos') {
      return {};
    }
    return raw
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet();
  }

  String _formatCoordinates(String value) {
    final matches = RegExp(r'-?\d+(?:\.\d+)?').allMatches(value).toList();
    if (matches.length < 2) return value;

    final lat = double.tryParse(matches[0].group(0) ?? '');
    final lng = double.tryParse(matches[1].group(0) ?? '');

    if (lat == null || lng == null) return value;
    return '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
  }
}

enum OperationalMovementField {
  commercialName,
  clientName,
  address,
  observations,
  phone,
  resources,
  location,
  route,
  frequency,
  createClient,
  deleteClient,
}

class _ClientAccumulator {
  final String externalId;
  String businessName;
  final List<int> changeIds = [];
  final Map<OperationalMovementField, _FieldAccumulator> fields = {};

  _ClientAccumulator({required this.externalId, required this.businessName});

  void addChange(
    OperationalMovementField field, {
    required String before,
    required String after,
    required DateTime createdAt,
  }) {
    final entry = fields.putIfAbsent(
      field,
      () => _FieldAccumulator(
        before: before,
        after: after,
        firstAt: createdAt,
        lastAt: createdAt,
      ),
    );

    if (createdAt.isBefore(entry.firstAt)) {
      entry.before = before;
      entry.firstAt = createdAt;
    }

    if (createdAt.isAfter(entry.lastAt) ||
        createdAt.isAtSameMomentAs(entry.lastAt)) {
      entry.after = after;
      entry.lastAt = createdAt;
    }
  }

  OperationalClientMovement toMovement() {
    final changes =
        fields.entries
            .map(
              (entry) => OperationalFieldChange(
                field: entry.key,
                before: entry.value.before,
                after: entry.value.after,
              ),
            )
            .where((change) => change.instructionLines.isNotEmpty)
            .toList()
          ..sort((a, b) => a.field.index.compareTo(b.field.index));

    return OperationalClientMovement(
      externalId: externalId,
      businessName: businessName,
      changes: changes,
      changeIds: changeIds.where((id) => id > 0).toList(),
    );
  }
}

class _FieldAccumulator {
  String before;
  String after;
  DateTime firstAt;
  DateTime lastAt;

  _FieldAccumulator({
    required this.before,
    required this.after,
    required this.firstAt,
    required this.lastAt,
  });
}

class _OperationalPeriod {
  final DateTime start;
  final DateTime end;

  _OperationalPeriod(this.start, this.end);
}

class _OperationalMemoPdfBuilder {
  final OperationalMovementReport report;
  final _PdfImageData leftLogo;
  final _PdfImageData rightLogo;
  final List<_PdfPageContent> _pages = [];

  _OperationalMemoPdfBuilder(
    this.report, {
    required this.leftLogo,
    required this.rightLogo,
  });

  List<int> build() {
    _layoutPages();
    return _writePdf();
  }

  void _layoutPages() {
    var page = _PdfPageContent();
    var y = 700.0;

    void addLine(
      String text, {
      double size = 10,
      bool bold = false,
      double gap = 14,
      double x = 54,
      String color = '0 0 0',
    }) {
      if (y < 72) {
        _pages.add(page);
        page = _PdfPageContent();
        y = 700;
      }
      page.lines.add(_PdfTextLine(text, x, y, size, bold, color));
      y -= gap;
    }

    void addRule({double gap = 16}) {
      if (y < 80) {
        _pages.add(page);
        page = _PdfPageContent();
        y = 700;
      }
      page.rects.add(_PdfRect(54, y - 2, 504, 0.8, '0 0 0'));
      y -= gap;
    }

    void addSectionHeading(String text) {
      if (y < 90) {
        _pages.add(page);
        page = _PdfPageContent();
        y = 700;
      }
      page.rects.add(_PdfRect(50, y - 5, 512, 19, '0.92 0.94 0.96'));
      page.rects.add(_PdfRect(50, y - 5, 3, 19, '0 0 0'));
      page.lines.add(_PdfTextLine(text, 60, y, 10.5, true, '0 0 0'));
      y -= 26;
    }

    addLine('Tizayuca, Hidalgo - ${_longDate(report.generatedAt)}', size: 10);
    y -= 12;
    addLine('Dirigido a:', bold: true);
    addLine('CRS - Correcciones operacionales FROG');
    y -= 8;
    addLine(
      'Por medio del presente se solicitan las siguientes correcciones operacionales en FROG,',
      size: 10,
    );
    addLine(
      'derivadas de la validacion territorial realizada en campo con Territorio Atlas.',
      size: 10,
    );
    y -= 8;
    addLine('Periodo: ${report.periodLabel} (${report.scopeLabel})');
    addLine(
      'Ruta: ${report.route ?? '-'}    Frecuencia: ${report.frequency ?? '-'}',
    );
    y -= 14;

    if (report.clients.isEmpty) {
      addLine(
        'No hay movimientos operacionales pendientes para el periodo seleccionado.',
      );
    }

    for (final client in report.clients) {
      addRule(gap: 18);
      addLine(
        'NUMERO FROG: ${client.externalId}',
        size: 9.5,
        bold: true,
        gap: 15,
      );
      addLine('CLIENTE: ${client.businessName}', size: 15, bold: true, gap: 22);
      addLine('MOVIMIENTOS DETECTADOS:', size: 10.5, bold: true, gap: 18);

      for (final change in client.changes) {
        addSectionHeading(change.title);
        for (final line in change.instructionLines) {
          for (final wrapped in _wrap(line, 82)) {
            addLine(
              wrapped,
              size: 10.5,
              gap: 15,
              x: 62,
              color: '0.04 0.04 0.04',
            );
          }
        }
        y -= 6;
      }

      y -= 26;
    }

    _pages.add(page);
  }

  List<int> _writePdf() {
    final objects = <String>[];
    final pageObjectNumbers = <int>[];
    final fontRegularObject = 3 + _pages.length * 2;
    final fontBoldObject = fontRegularObject + 1;
    final leftLogoObject = fontBoldObject + 1;
    final rightLogoObject = fontBoldObject + 2;

    objects.add('<< /Type /Catalog /Pages 2 0 R >>');
    objects.add('');

    for (var i = 0; i < _pages.length; i++) {
      final contentObject = 3 + i * 2;
      final pageObject = contentObject + 1;
      pageObjectNumbers.add(pageObject);
      objects.add(_pageContentStream(_pages[i], i + 1, _pages.length));
      objects.add(
        '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
        '/Resources << '
        '/Font << /F1 $fontRegularObject 0 R /F2 $fontBoldObject 0 R >> '
        '/XObject << /ImJarritos $leftLogoObject 0 R /ImRedCola $rightLogoObject 0 R >> '
        '>> '
        '/Contents $contentObject 0 R >>',
      );
    }

    objects[1] =
        '<< /Type /Pages /Kids [${pageObjectNumbers.map((n) => '$n 0 R').join(' ')}] /Count ${_pages.length} >>';
    objects.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
    objects.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>');
    objects.add(_imageObject(leftLogo));
    objects.add(_imageObject(rightLogo));

    final buffer = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[0];

    for (var i = 0; i < objects.length; i++) {
      offsets.add(buffer.length);
      buffer.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
    }

    final xrefOffset = buffer.length;
    buffer.write('xref\n0 ${objects.length + 1}\n');
    buffer.write('0000000000 65535 f \n');
    for (var i = 1; i < offsets.length; i++) {
      buffer.write('${offsets[i].toString().padLeft(10, '0')} 00000 n \n');
    }
    buffer.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n');
    buffer.write('startxref\n$xrefOffset\n%%EOF');

    return buffer.toString().codeUnits;
  }

  String _pageContentStream(
    _PdfPageContent page,
    int pageNumber,
    int pageCount,
  ) {
    final stream = StringBuffer();
    stream.writeln('0.92 0.94 0.96 rg 0 742 612 50 re f');
    stream.writeln('0 0 0 RG 40 736 m 572 736 l S');
    stream.writeln('0 0 0 RG 40 724 m 572 724 l S');
    _image(stream, 'ImJarritos', 42, 748, 82, 34);
    _image(stream, 'ImRedCola', 492, 748, 78, 34);
    _center(
      stream,
      'EMBOTELLADORA MEXICANA, S.A. DE C.V.',
      766,
      12,
      bold: true,
    );
    _center(
      stream,
      'CENTRO DE DISTRIBUCION OPERATIVO TIZAYUCA EQUIPO 3',
      752,
      9,
    );
    _center(
      stream,
      'INSTRUCCIONES OPERACIONALES PARA CRS',
      738,
      10,
      bold: true,
    );

    for (final rect in page.rects) {
      stream.writeln(
        '${rect.color} rg ${rect.x} ${rect.y} ${rect.width} ${rect.height} re f',
      );
    }

    for (final line in page.lines) {
      _text(
        stream,
        line.text,
        line.x,
        line.y,
        line.size,
        bold: line.bold,
        color: line.color,
      );
    }

    stream.writeln('0 0 0 RG 40 44 m 572 44 l S');
    _text(
      stream,
      'Pagina $pageNumber de $pageCount',
      46,
      28,
      9,
      color: '0 0 0',
    );
    _text(
      stream,
      'Territorio Atlas Propiedad de Charly',
      450,
      28,
      9,
      color: '0 0 0',
    );

    final content = stream.toString();
    return '<< /Length ${content.length} >>\nstream\n$content\nendstream';
  }

  String _imageObject(_PdfImageData image) {
    final stream = String.fromCharCodes(image.compressedRgb);
    return '<< /Type /XObject /Subtype /Image '
        '/Width ${image.width} /Height ${image.height} '
        '/ColorSpace /DeviceRGB /BitsPerComponent 8 '
        '/Filter /FlateDecode /Length ${image.compressedRgb.length} >>\n'
        'stream\n$stream\nendstream';
  }

  void _image(
    StringBuffer stream,
    String name,
    double x,
    double y,
    double width,
    double height,
  ) {
    stream.writeln('q $width 0 0 $height $x $y cm /$name Do Q');
  }

  void _center(
    StringBuffer stream,
    String text,
    double y,
    double size, {
    bool bold = false,
  }) {
    final width = text.length * size * 0.28;
    _text(stream, text, max(40, 306 - width), y, size, bold: bold);
  }

  void _text(
    StringBuffer stream,
    String text,
    double x,
    double y,
    double size, {
    bool bold = false,
    String color = '0 0 0',
  }) {
    final font = bold ? 'F2' : 'F1';
    stream.writeln(
      '$color rg BT /$font $size Tf $x $y Td (${_escape(text)}) Tj ET',
    );
  }

  String _escape(String value) {
    return _plain(
      value,
    ).replaceAll(r'\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)');
  }

  List<String> _wrap(String text, int width) {
    final words = text.split(' ');
    final lines = <String>[];
    var current = '';
    for (final word in words) {
      final candidate = current.isEmpty ? word : '$current $word';
      if (candidate.length > width && current.isNotEmpty) {
        lines.add(current);
        current = word;
      } else {
        current = candidate;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  String _longDate(DateTime date) {
    const months = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    return '${date.day} de ${months[date.month - 1]} de ${date.year}';
  }

  String _plain(String value) {
    return value
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('Á', 'A')
        .replaceAll('É', 'E')
        .replaceAll('Í', 'I')
        .replaceAll('Ó', 'O')
        .replaceAll('Ú', 'U')
        .replaceAll('ñ', 'n')
        .replaceAll('Ñ', 'N')
        .replaceAll('—', '-');
  }
}

class _PdfPageContent {
  final List<_PdfRect> rects = [];
  final List<_PdfTextLine> lines = [];
}

class _PdfTextLine {
  final String text;
  final double x;
  final double y;
  final double size;
  final bool bold;
  final String color;

  _PdfTextLine(this.text, this.x, this.y, this.size, this.bold, this.color);
}

class _PdfRect {
  final double x;
  final double y;
  final double width;
  final double height;
  final String color;

  _PdfRect(this.x, this.y, this.width, this.height, this.color);
}

class _PdfImageData {
  final int width;
  final int height;
  final List<int> compressedRgb;

  _PdfImageData({
    required this.width,
    required this.height,
    required this.compressedRgb,
  });
}
