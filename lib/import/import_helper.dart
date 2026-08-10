import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:spreadsheet_decoder/spreadsheet_decoder.dart';
import 'package:tracker_osm/services/client_service.dart';
import 'erp_zip_importer.dart';

class ImportHelper {
  // ================= ERP AUTOMÁTICO =================

  static Future<String> importERPAutomatic() async {
    try {
      final rows = await ErpZipImporter.importLatestZip();

      if (rows.isEmpty) {
        return "No se encontraron clientes en ERP";
      }

      final importSummary = await ClientService().importClients(rows);

      return '''
Importación ERP automática completada

Nuevos: ${importSummary['inserted']}
Actualizados: ${importSummary['updated']}
Ignorados: ${importSummary['ignored']}
''';
    } catch (e, stack) {
      debugPrint("ERROR ERP AUTO: $e");
      debugPrintStack(stackTrace: stack);

      return "Error ERP: $e";
    }
  }

  // ================= EXCEL MANUAL =================

  static Future<String> importFromExcel() async {
    try {
      final fileResult = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );

      if (fileResult == null) {
        return 'Importación cancelada';
      }

      final pickedFile = fileResult.files.single;

      Uint8List? bytes = pickedFile.bytes;

      if (bytes == null) {
        final path = pickedFile.path;
        if (path == null) {
          return 'No se pudo leer el archivo';
        }
        bytes = await File(path).readAsBytes();
      }

      final decoder = SpreadsheetDecoder.decodeBytes(bytes, update: true);

      if (decoder.tables.isEmpty) {
        return 'El archivo no contiene hojas válidas';
      }

      final table = decoder.tables.values.first;

      if (table.rows.length <= 1) {
        return 'Archivo vacío';
      }

      List<Map<String, dynamic>> rows = [];

      for (int i = 1; i < table.rows.length; i++) {
        final r = table.rows[i];

        if (r.length < 20) continue;

        rows.add({
          'external_id': r[0]?.toString(),

          'business_name': r[1]?.toString() ?? '',
          'client_name': r[2]?.toString() ?? '',
          'last_name_p': r[3]?.toString() ?? '',
          'last_name_m': r[4]?.toString() ?? '',

          'street': r[5]?.toString() ?? '',
          'number': r[6]?.toString() ?? '',
          'street1': r[7]?.toString() ?? '',
          'street2': r[8]?.toString() ?? '',
          'colonia': r[9]?.toString() ?? '',
          'postal_code': r[10]?.toString() ?? '',
          'phone': r.length > 20 ? r[20]?.toString() ?? '' : '',

          'frequency': int.tryParse(r[11]?.toString() ?? '0') ?? 0,

          'route_order': int.tryParse(r[12]?.toString() ?? '0') ?? 0,

          'has_fridge': r[13]?.toString() == '1' ? 1 : 0,
          'has_display': r[14]?.toString() == '1' ? 1 : 0,
          'has_cooler': r[15]?.toString() == '1' ? 1 : 0,
          'has_tables': r[16]?.toString() == '1' ? 1 : 0,

          'lat': double.tryParse(r[17]?.toString() ?? '0') ?? 0.0,

          'lng': double.tryParse(r[18]?.toString() ?? '0') ?? 0.0,

          'observations': r.length > 19 ? r[19]?.toString() ?? '' : '',
        });
      }

      final importSummary = await ClientService().importClients(rows);

      return '''
Importación Excel completada

Nuevos: ${importSummary['inserted']}
Actualizados: ${importSummary['updated']}
Ignorados: ${importSummary['ignored']}
''';
    } catch (e, stack) {
      debugPrint('ERROR IMPORTACIÓN EXCEL: $e');
      debugPrintStack(stackTrace: stack);

      return 'Error: $e';
    }
  }
}
