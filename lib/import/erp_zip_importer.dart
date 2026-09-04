import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class ErpZipImporter {
  static const erpFolder = '/storage/emulated/0/froid/backup/';

  static Future<List<Map<String, dynamic>>> importLatestZip() async {
    final dir = Directory(erpFolder);

    if (!await dir.exists()) {
      throw Exception('No se encontro carpeta ERP:\n$erpFolder');
    }

    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.zip'))
        .toList();

    if (files.isEmpty) {
      throw Exception('No se encontraron archivos ZIP en ERP');
    }

    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    return importZip(files.first.path);
  }

  static Future<List<Map<String, dynamic>>> importZip(String path) async {
    final file = File(path);

    if (!await file.exists()) {
      throw Exception('El archivo seleccionado no existe');
    }

    if (path.toLowerCase().endsWith('.zip')) {
      return _processZip(path);
    }

    if (path.toLowerCase().endsWith('.db')) {
      return _processDb(path);
    }

    throw Exception('Formato de archivo no soportado');
  }

  static Future<List<Map<String, dynamic>>> importDailySales(
    String path,
  ) async {
    final file = File(path);

    if (!await file.exists()) {
      throw Exception('El archivo seleccionado no existe');
    }

    if (path.toLowerCase().endsWith('.zip')) {
      return _processDailyZip(path);
    }

    if (path.toLowerCase().endsWith('.db')) {
      return _processDailyDb(path);
    }

    throw Exception('Formato de archivo no soportado');
  }

  static Future<List<Map<String, dynamic>>> _processZip(String zipPath) async {
    final dbPath = await _extractDbFromZip(
      zipPath: zipPath,
      tempFileName: 'erp_import.db',
    );

    return _processDb(dbPath);
  }

  static Future<List<Map<String, dynamic>>> _processDb(String dbPath) async {
    final db = await openDatabase(dbPath, readOnly: true);

    final routeResult = await db.rawQuery('''
      SELECT *
      FROM SYS_PARAMETROS
      LIMIT 1
    ''');

    final routeCode =
        int.tryParse(routeResult.first['VTARUT_CODIGO_K']?.toString() ?? '0') ??
        0;

    final clientColumns = await _tableColumns(db, 'CTE_CLIENTE');
    final programColumns = await _tableColumns(db, 'CTE_PROGRAMA');
    final phoneColumn = _firstExistingColumn(clientColumns, const [
      'CTECLI_TELEFONO',
      'CTECLI_TEL',
      'CTEDIR_TELEFONO',
      'CTEDIR_TEL',
      'CTECLI_CELULAR',
      'CTEDIR_CELULAR',
    ]);
    final phoneSelect = phoneColumn == null
        ? "'' AS TELEFONO_ATLAS"
        : 'CLI.$phoneColumn AS TELEFONO_ATLAS';
    final canReadVisitStatus = programColumns.containsAll(const {
      'CTECLI_CODIGO_K',
      'CTEDIR_CODIGO_K',
      'CTEPRO_DIA_K',
      'CTEPRO_TIPO_K',
      'CTEPRO_VISITADO',
    });
    final visitStatusSelect = canReadVisitStatus
        ? '''
        CASE
          WHEN EXISTS (
            SELECT 1
            FROM CTE_PROGRAMA PRO
            WHERE PRO.CTECLI_CODIGO_K = CLI.CTECLI_CODIGO_K
              AND PRO.CTEDIR_CODIGO_K = CLI.CTEDIR_CODIGO_K
              AND DATE(PRO.CTEPRO_DIA_K) = DATE(?)
              AND PRO.CTEPRO_TIPO_K = 0
              AND CAST(PRO.CTEPRO_VISITADO AS INTEGER) = 1
          ) THEN 1
          ELSE 0
        END AS FROID_VISITADO_TODAY
        '''
        : '0 AS FROID_VISITADO_TODAY';

    final rows = await db.rawQuery('''
      SELECT
        CLI.CTECLI_CODIGO_K,
        CLI.CTECLI_DENCOMERCIA,
        CLI.CTEDIR_NOMBRE,
        CLI.CTEDIR_APELLPAT,
        CLI.CTEDIR_APELLMAT,
        CLI.CTEDIR_CODIGO_K,
        CLI.CTEDIR_SECUENCIA,
        CLI.CTEDIR_CALLE,
        CLI.CTEDIR_CALLENUMEXT,
        CLI.CTEDIR_CALLEENTRE1,
        CLI.CTEDIR_CALLEENTRE2,
        CLI.CTEDIR_COLONIA,
        CLI.CTEDIR_CP,
        CLI.CTEPFR_CODIGO_K,
        CLI.MAP_X,
        CLI.MAP_Y,
        CLI.CTECLI_OBSERVACIONES,
        $phoneSelect,
        $visitStatusSelect
      FROM CTE_CLIENTE CLI
      WHERE CLI.MAP_X IS NOT NULL
        AND CLI.MAP_Y IS NOT NULL
    ''', canReadVisitStatus ? [_todayIsoDate()] : null);

    await db.close();

    final resultRows = <Map<String, dynamic>>[];

    for (final row in rows) {
      final lat = double.tryParse(row['MAP_Y']?.toString() ?? '0') ?? 0.0;
      final lng = double.tryParse(row['MAP_X']?.toString() ?? '0') ?? 0.0;

      resultRows.add({
        'route': routeCode,
        'external_id': row['CTECLI_CODIGO_K']?.toString(),
        'external_branch_id': row['CTEDIR_CODIGO_K']?.toString(),
        'business_name': row['CTECLI_DENCOMERCIA'] ?? '',
        'client_name': row['CTEDIR_NOMBRE'] ?? '',
        'last_name_p': row['CTEDIR_APELLPAT'] ?? '',
        'last_name_m': row['CTEDIR_APELLMAT'] ?? '',
        'street': row['CTEDIR_CALLE'] ?? '',
        'number': row['CTEDIR_CALLENUMEXT'] ?? '',
        'street1': row['CTEDIR_CALLEENTRE1'] ?? '',
        'street2': row['CTEDIR_CALLEENTRE2'] ?? '',
        'colonia': row['CTEDIR_COLONIA'] ?? '',
        'postal_code': row['CTEDIR_CP'] ?? '',
        'phone': row['TELEFONO_ATLAS']?.toString() ?? '',
        'frequency':
            int.tryParse(row['CTEPFR_CODIGO_K']?.toString() ?? '0') ?? 0,
        'route_order':
            int.tryParse(row['CTEDIR_SECUENCIA']?.toString() ?? '0') ?? 0,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'lat': lat,
        'lng': lng,
        'observations': row['CTECLI_OBSERVACIONES'] ?? '',
        'source_type': 'froid_client_import',
        'froid_visitado_today':
            int.tryParse(row['FROID_VISITADO_TODAY']?.toString() ?? '0') ?? 0,
      });
    }

    return resultRows;
  }

  static String _todayIsoDate() {
    return DateTime.now().toIso8601String().substring(0, 10);
  }

  static Future<Set<String>> _tableColumns(Database db, String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows
        .map((row) => row['name']?.toString().toUpperCase())
        .whereType<String>()
        .toSet();
  }

  static String? _firstExistingColumn(Set<String> columns, List<String> names) {
    for (final name in names) {
      if (columns.contains(name.toUpperCase())) return name;
    }
    return null;
  }

  static Future<List<Map<String, dynamic>>> _processDailyZip(
    String zipPath,
  ) async {
    final dbPath = await _extractDbFromZip(
      zipPath: zipPath,
      tempFileName: 'erp_daily_import.db',
    );

    return _processDailyDb(dbPath);
  }

  static Future<List<Map<String, dynamic>>> _processDailyDb(
    String dbPath,
  ) async {
    final db = await openDatabase(dbPath, readOnly: true);

    final rows = await db.rawQuery('''
      SELECT
        ENC.PEDCTE_FECHAVTA as sale_date,
        ENC.CTECLI_CODIGO_K as customer_id,
        CLI.CTECLI_DENCOMERCIA as business_name,
        ENC.CFGPTF_CODIGO_K as route,
        DET.PRODUC_CODIGO_K as product_code,
        DET.PEDCTED_CANTSOL_UNI as requested_units,
        DET.PEDCTED_CANTSOL_PZA as requested_pieces
      FROM PED_CLIENTEENC ENC
      INNER JOIN PED_CLIENTEDET DET
        ON ENC.PEDCTE_SERIE_K = DET.PEDCTE_SERIE_K
       AND ENC.PEDCTE_FOLIO_K = DET.PEDCTE_FOLIO_K
      LEFT JOIN CTE_CLIENTE CLI
        ON ENC.CTECLI_CODIGO_K = CLI.CTECLI_CODIGO_K
    ''');

    await db.close();

    final batchId = DateTime.now().millisecondsSinceEpoch;

    return rows.map((row) {
      final saleDate = _normalizeSaleDate(row['sale_date']);
      final productCode = row['product_code']?.toString() ?? '';

      return {
        'sale_date': saleDate,
        'year_month': saleDate.length >= 7 ? saleDate.substring(0, 7) : '',
        'customer_id': row['customer_id']?.toString() ?? '',
        'business_name': row['business_name']?.toString() ?? '',
        'route': row['route']?.toString() ?? '',
        'product_code': productCode,
        'brand': '',
        'presentation': '',
        'commercial_product_key': productCode,
        'requested_units': _toDouble(row['requested_units']),
        'requested_pieces': _toDouble(row['requested_pieces']),
        'requested_boxes': 0.0,
        'import_batch_id': batchId,
        'source_type': 'erp_daily',
      };
    }).toList();
  }

  static Future<String> _extractDbFromZip({
    required String zipPath,
    required String tempFileName,
  }) async {
    final file = File(zipPath);
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    ArchiveFile? dbFile;
    for (final entry in archive) {
      if (entry.name.toLowerCase().endsWith('.db')) {
        dbFile = entry;
        break;
      }
    }

    if (dbFile == null) {
      throw Exception('El ZIP no contiene archivo .db');
    }

    final tempDir = await getTemporaryDirectory();
    final dbPath = '${tempDir.path}/$tempFileName';
    final extracted = dbFile.content as List<int>;
    final dbDiskFile = File(dbPath);

    await dbDiskFile.writeAsBytes(extracted, flush: true);
    return dbPath;
  }

  static String _normalizeSaleDate(Object? value) {
    final raw = value?.toString().trim() ?? '';
    if (raw.isEmpty) return '';

    final isoCandidate = raw.replaceFirst(' ', 'T');
    final parsedIso = DateTime.tryParse(isoCandidate);
    if (parsedIso != null) {
      return parsedIso.toIso8601String().substring(0, 10);
    }

    final datePart = raw.split(' ').first;
    final slashParts = datePart.split('/');
    if (slashParts.length == 3) {
      final first = slashParts[0].padLeft(2, '0');
      final second = slashParts[1].padLeft(2, '0');
      final third = slashParts[2];

      if (third.length == 4) {
        return '$third-$second-$first';
      }
    }

    final dashParts = datePart.split('-');
    if (dashParts.length == 3 && dashParts[0].length == 4) {
      final year = dashParts[0];
      final month = dashParts[1].padLeft(2, '0');
      final day = dashParts[2].padLeft(2, '0');
      return '$year-$month-$day';
    }

    return datePart;
  }

  static double _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }
}
