import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import '../db/sales_history_repository.dart';
import '../import/erp_zip_importer.dart';
import '../db/daily_sales_repository.dart';
import 'package:path_provider/path_provider.dart';
import '../db/database_helper.dart';

class SalesImportService {
  final repository = SalesHistoryRepository();
  final dailyRepository = DailySalesRepository();

  Future<String> importSalesCsv() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (result == null) {
        return 'Importación cancelada';
      }

      final path = result.files.single.path;

      if (path == null) {
        return 'Archivo inválido';
      }

      final file = File(path);

      final lines = await file
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .toList();

      if (lines.length <= 1) {
        return 'CSV vacío';
      }

      final headers = lines.first.split(';');

      final sales = <Map<String, dynamic>>[];

      for (int i = 1; i < lines.length; i++) {
        final cols = lines[i].split(';');

        if (cols.length < headers.length) {
          continue;
        }

        final row = <String, dynamic>{};

        for (int j = 0; j < headers.length; j++) {
          row[headers[j].trim()] = cols[j].trim();
        }

        final saleDate = row['FECHA'] ?? '';

        final parsedDateParts = saleDate.split(' ')[0].split('/');

        String yearMonth = '';

        if (parsedDateParts.length == 3) {
          final month = parsedDateParts[1];
          final year = parsedDateParts[2];

          yearMonth = '$year-${month.padLeft(2, '0')}';
        }
        sales.add({
          'sale_date': saleDate,

          'year_month': yearMonth,

          'customer_id': int.tryParse(row['CLIENTE'] ?? '0') ?? 0,

          'business_name': row['RAZON_SOCIAL'] ?? '',

          'product_id': int.tryParse(row['PRODUCTO'] ?? '0') ?? 0,

          'brand': row['MARCA'] ?? '',

          'presentation': row['PRESENTACION'] ?? '',

          'commercial_product_key': '${row['MARCA']}_${row['PRESENTACION']}',

          'frequency': row['FRECUENCIA'] ?? '',

          'route': row['RUTA_PREVENTA'] ?? '',

          'requested_boxes': double.tryParse(row['TOTAL_SOL'] ?? '0') ?? 0,

          'sold_boxes': double.tryParse(row['TOTAL'] ?? '0') ?? 0,

          'difference_boxes': double.tryParse(row['DIFERENCIA'] ?? '0') ?? 0,

          'import_batch_id': DateTime.now().millisecondsSinceEpoch,
        });
      }

      await repository.replaceSalesBatch(sales);

      final total = await repository.totalSalesRows();

      return '''
Ventas importadas correctamente

Registros: $total
''';
    } catch (e, stack) {
      debugPrint('$e');
      debugPrintStack(stackTrace: stack);

      return 'Error importando ventas: $e';
    }
  }

  Future<String> importMonthlySalesCsv() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (result == null) {
        return 'Importación cancelada';
      }

      final path = result.files.single.path;

      if (path == null) {
        return 'Archivo inválido';
      }

      final file = File(path);

      final lines = await file
          .openRead()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .toList();

      if (lines.length <= 1) {
        return 'CSV vacío';
      }

      final headers = lines.first.split(';');

      final sales = <Map<String, dynamic>>[];

      String detectedMonth = '';

      for (int i = 1; i < lines.length; i++) {
        final cols = lines[i].split(';');

        if (cols.length < headers.length) {
          continue;
        }

        final row = <String, dynamic>{};

        for (int j = 0; j < headers.length; j++) {
          row[headers[j].trim()] = cols[j].trim();
        }

        final saleDate = row['FECHA'] ?? '';

        final parsedDateParts = saleDate.split(' ')[0].split('/');

        String yearMonth = '';

        if (parsedDateParts.length == 3) {
          final month = parsedDateParts[1];
          final year = parsedDateParts[2];

          yearMonth = '$year-${month.padLeft(2, '0')}';
        }

        if (detectedMonth.isEmpty) {
          detectedMonth = yearMonth;
        }

        sales.add({
          'sale_date': saleDate,

          'year_month': yearMonth,

          'customer_id': int.tryParse(row['CLIENTE'] ?? '0') ?? 0,

          'business_name': row['RAZON_SOCIAL'] ?? '',

          'product_id': int.tryParse(row['PRODUCTO'] ?? '0') ?? 0,

          'brand': row['MARCA'] ?? '',

          'presentation': row['PRESENTACION'] ?? '',

          'commercial_product_key': '${row['MARCA']}_${row['PRESENTACION']}',

          'frequency': row['FRECUENCIA'] ?? '',

          'route': row['RUTA_PREVENTA'] ?? '',

          'requested_boxes': double.tryParse(row['TOTAL_SOL'] ?? '0') ?? 0,

          'sold_boxes': double.tryParse(row['TOTAL'] ?? '0') ?? 0,

          'difference_boxes': double.tryParse(row['DIFERENCIA'] ?? '0') ?? 0,

          'import_batch_id': DateTime.now().millisecondsSinceEpoch,
        });
      }

      if (detectedMonth.isEmpty) {
        return 'No se detectó mes válido';
      }

      await repository.replaceMonthSales(
        yearMonth: detectedMonth,
        sales: sales,
      );

      return '''
Importación mensual completada

Mes: $detectedMonth
Registros: ${sales.length}
''';
    } catch (e, stack) {
      debugPrint('$e');
      debugPrintStack(stackTrace: stack);

      return 'Error importando mes: $e';
    }
  }

  Future<String> importDailySales() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip', 'db'],
      );

      if (result == null) {
        return 'Importación cancelada';
      }

      final path = result.files.single.path;

      if (path == null) {
        return 'Archivo inválido';
      }

      final sales = await ErpZipImporter.importDailySales(path);
      if (sales.isEmpty) {
        return 'No se encontraron movimientos diarios para importar';
      }

      await dailyRepository.replaceDailySales(sales);
      final directory = await getExternalStorageDirectory();

      if (directory != null) {
        final atlasFolder = Directory(
          '${directory.path}/TerritorioAtlas/tablas',
        );

        if (!await atlasFolder.exists()) {
          await atlasFolder.create(recursive: true);
        }

        final csvFile = File('${atlasFolder.path}/daily_sales_cache.csv');

        final buffer = StringBuffer();

        buffer.writeln(
          'sale_date,customer_id,business_name,route,product_code,requested_units,requested_pieces',
        );

        final db = await DatabaseHelper.instance.database;

        final allRows = await db.query('daily_sales_cache');

        for (final row in allRows) {
          buffer.writeln(
            '${row['sale_date']},'
            '${row['customer_id']},'
            '${row['business_name']},'
            '${row['route']},'
            '${row['product_code']},'
            '${row['requested_units']},'
            '${row['requested_pieces']}',
          );
        }

        await csvFile.writeAsString(buffer.toString());
      }

      return '''
Importación diaria leída correctamente

Movimientos importados:
${sales.length}
''';
    } catch (e, stack) {
      debugPrint('$e');
      debugPrintStack(stackTrace: stack);

      return 'Error importando ventas diarias: $e';
    }
  }
}
