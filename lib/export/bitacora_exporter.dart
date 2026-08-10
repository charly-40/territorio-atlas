import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class BitacoraExporter {
  static const headers = [
    "fecha",
    "cliente_id",
    "business_name",
    "tipo_cambio",
    "valor_anterior",
    "valor_nuevo",
    "lat",
    "lng",
  ];

  // ================= XLSX =================

  static Future<File> exportToExcel(List<Map<String, dynamic>> changes) async {
    final excel = Excel.createExcel();
    final sheet = excel['Bitacora'];

    sheet.appendRow(headers);

    for (var c in changes) {
      DateTime dt = DateTime.parse(c['created_at']);

      sheet.appendRow([
        dt.toIso8601String().substring(0, 10),
        c['external_id'] ?? "",
        c['business_name'] ?? "",
        c['change_type'] ?? "",
        c['old_value'] ?? "",
        c['new_value'] ?? "",
        c['client_lat'] ?? "",
        c['client_lng'] ?? "",
      ]);
    }

    final dir = await getApplicationDocumentsDirectory();

    final file = File("${dir.path}/bitacora_hoy.xlsx");

    final bytes = excel.encode();

    await file.writeAsBytes(bytes!);

    return file;
  }

  // ================= CSV =================

  static Future<File> exportToCSV(List<Map<String, dynamic>> changes) async {
    final dir = await getApplicationDocumentsDirectory();

    final file = File("${dir.path}/bitacora_hoy.csv");

    final buffer = StringBuffer();

    buffer.writeln(headers.join(","));

    for (var c in changes) {
      DateTime dt = DateTime.parse(c['created_at']);

      buffer.writeln(
        [
          dt.toIso8601String().substring(0, 10),
          c['external_id'] ?? "",
          c['business_name'] ?? "",
          c['change_type'] ?? "",
          c['old_value'] ?? "",
          c['new_value'] ?? "",
          c['client_lat'] ?? "",
          c['client_lng'] ?? "",
        ].join(","),
      );
    }

    await file.writeAsString(buffer.toString());

    return file;
  }

  // ================= SHARE =================

  static Future<void> shareFile(File file) async {
    await Share.shareXFiles([XFile(file.path)]);
  }

  static Future<File> saveTextReport(
    String reportText, {
    String? fileName,
  }) async {
    final dir = await getApplicationDocumentsDirectory();

    final now = DateTime.now().toIso8601String().substring(0, 10);

    final safeFileName = fileName ?? 'oficio_crs_$now.txt';

    final file = File('${dir.path}/$safeFileName');

    await file.writeAsString(reportText);

    return file;
  }

  static Future<File> exportConsolidatedToCSV(
    List<Map<String, dynamic>> clientes,
  ) async {
    final dir = await getApplicationDocumentsDirectory();

    final file = File("${dir.path}/bitacora_operativa.csv");

    final buffer = StringBuffer();

    // encabezados
    buffer.writeln("external_id,business_name,campo,antes,despues");

    for (var c in clientes) {
      final externalId = c['external_id'] ?? '';
      final businessName = c['business_name'] ?? '';
      final cambios = c['cambios'] as Map<String, dynamic>;

      for (var entry in cambios.entries) {
        final campo = entry.key;
        final before = entry.value['before'] ?? '';
        final after = entry.value['after'] ?? '';

        buffer.writeln("$externalId,$businessName,$campo,$before,$after");
      }
    }

    await file.writeAsString(buffer.toString());

    return file;
  }
}
