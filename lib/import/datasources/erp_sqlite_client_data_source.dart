import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class ErpSqliteClientDataSource {
  static const erpPath = '/storage/emulated/0/froid/backup/';

  Future<List<Map<String, dynamic>>> fetchClients() async {
    final dir = Directory(erpPath);

    if (!dir.existsSync()) {
      throw Exception('ERP path not found');
    }

    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.db.zip'))
        .toList();

    if (files.isEmpty) {
      throw Exception('No ERP files');
    }

    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    final latest = files.first;

    final tempDir = await getDatabasesPath();
    final zipPath = join(tempDir, 'erp_temp.zip');
    await latest.copy(zipPath);

    final inputStream = InputFileStream(zipPath);
    final archive = ZipDecoder().decodeBuffer(inputStream);

    final dbFile = archive.files.firstWhere((f) => f.name.endsWith('.db'));

    final extractedPath = join(tempDir, dbFile.name);
    final output = File(extractedPath);
    await output.writeAsBytes(dbFile.content as List<int>);

    final db = await openDatabase(extractedPath);

    // ⚠️ VALIDAR ESQUEMA MÍNIMO
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='clients'",
    );

    if (tables.isEmpty) {
      await db.close();
      throw Exception('ERP schema invalid');
    }

    final result = await db.query('clients');

    await db.close();

    return result.map((row) {
      return {
        'external_id': row['external_id']?.toString(),
        'business_name': row['business_name']?.toString() ?? '',
        'client_name': row['client_name']?.toString() ?? '',
        'last_name_p': row['last_name_p']?.toString() ?? '',
        'last_name_m': row['last_name_m']?.toString() ?? '',
        'street': row['street']?.toString() ?? '',
        'number': row['number']?.toString() ?? '',
        'street1': row['street1']?.toString() ?? '',
        'street2': row['street2']?.toString() ?? '',
        'colonia': row['colonia']?.toString() ?? '',
        'postal_code': row['postal_code']?.toString() ?? '',
        'phone': row['phone']?.toString() ?? '',
        'frequency': (row['frequency'] as num?)?.toInt() ?? 0,
        'route_order': (row['route_order'] as num?)?.toInt() ?? 0,
        'has_fridge': (row['has_fridge'] as num?)?.toInt() ?? 0,
        'has_display': (row['has_display'] as num?)?.toInt() ?? 0,
        'has_cooler': (row['has_cooler'] as num?)?.toInt() ?? 0,
        'has_tables': (row['has_tables'] as num?)?.toInt() ?? 0,
        'lat': (row['lat'] as num?)?.toDouble() ?? 0.0,
        'lng': (row['lng'] as num?)?.toDouble() ?? 0.0,
        'observations': row['observations']?.toString() ?? '',
      };
    }).toList();
  }
}
