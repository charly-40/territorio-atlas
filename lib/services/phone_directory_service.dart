import 'dart:io';

import 'package:excel/excel.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../db/database_helper.dart';
import '../export/export_helper.dart';
import 'client_service.dart';

enum PhoneDirectoryExportFormat {
  pdf('PDF', 'pdf'),
  txt('TXT', 'txt'),
  csv('CSV', 'csv'),
  xlsx('XLSX', 'xlsx');

  final String label;
  final String extension;

  const PhoneDirectoryExportFormat(this.label, this.extension);
}

class PhoneDirectoryEntry {
  final int clientId;
  final int route;
  final int frequency;
  final int routeOrder;
  final String externalId;
  final String externalBranchId;
  final String businessName;
  final String clientName;
  final String lastNameP;
  final String lastNameM;
  final String clientFullName;
  final String street;
  final String number;
  final String colonia;
  final String postalCode;
  final String phone;
  final String clientPhone;

  const PhoneDirectoryEntry({
    required this.clientId,
    required this.route,
    required this.frequency,
    required this.routeOrder,
    required this.externalId,
    required this.externalBranchId,
    required this.businessName,
    required this.clientName,
    required this.lastNameP,
    required this.lastNameM,
    required this.clientFullName,
    required this.street,
    required this.number,
    required this.colonia,
    required this.postalCode,
    required this.phone,
    required this.clientPhone,
  });

  String get addressLine {
    return [street, number].where((value) => value.isNotEmpty).join(' ');
  }

  bool matches(String query) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;

    return [
      businessName,
      clientFullName,
      externalId,
      externalBranchId,
      phone,
    ].any((value) => value.toLowerCase().contains(normalized));
  }

  bool get hasPhoneConflict {
    final directoryPhone = _normalizePhoneValue(phone);
    final currentClientPhone = _normalizePhoneValue(clientPhone);
    return directoryPhone.isNotEmpty &&
        currentClientPhone.isNotEmpty &&
        directoryPhone != currentClientPhone;
  }
}

class PhoneDirectoryEditInput {
  final String externalId;
  final String externalBranchId;
  final String businessName;
  final String clientName;
  final String lastNameP;
  final String lastNameM;
  final String phone;
  final String street;
  final String number;
  final String colonia;
  final String postalCode;

  const PhoneDirectoryEditInput({
    required this.externalId,
    required this.externalBranchId,
    required this.businessName,
    required this.clientName,
    required this.lastNameP,
    required this.lastNameM,
    required this.phone,
    required this.street,
    required this.number,
    required this.colonia,
    required this.postalCode,
  });
}

class PhoneDirectoryEditResult {
  final int clientFieldsChanged;
  final bool phoneDirectoryUpdated;
  final bool phoneConflictDetected;

  const PhoneDirectoryEditResult({
    required this.clientFieldsChanged,
    required this.phoneDirectoryUpdated,
    required this.phoneConflictDetected,
  });

  bool get changed => clientFieldsChanged > 0 || phoneDirectoryUpdated;
}

class PhoneDirectoryResult {
  final int created;
  final int updated;
  final int restored;
  final int unchanged;
  final int ignored;
  final int conflicts;

  const PhoneDirectoryResult({
    this.created = 0,
    this.updated = 0,
    this.restored = 0,
    this.unchanged = 0,
    this.ignored = 0,
    this.conflicts = 0,
  });

  String formatForDirectoryUpdate() {
    return '''
Directorio telefónico actualizado

Nuevos: $created
Actualizados: $updated
Sin cambio: $unchanged
Ignorados: $ignored
Conflictos: $conflicts
''';
  }

  String formatForImport() {
    return '''
Importación de directorio completada

Teléfonos restaurados: $restored
Sin cambio: $unchanged
Ignorados: $ignored
Conflictos: $conflicts
''';
  }
}

class PhoneDirectoryService {
  final DatabaseHelper _dbHelper;

  PhoneDirectoryService({DatabaseHelper? dbHelper})
    : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<PhoneDirectoryResult> createOrUpdateDirectory() async {
    final db = await _dbHelper.database;
    var created = 0;
    var updated = 0;
    var unchanged = 0;
    var ignored = 0;
    var conflicts = 0;

    await db.transaction((txn) async {
      final clients = await txn.query('clients', orderBy: 'id ASC');

      for (final client in clients) {
        final externalId = _normalizeExternalId(client['external_id']);
        if (externalId == null) {
          ignored++;
          continue;
        }

        final externalBranchId = _normalizeExternalBranchId(
          client['external_branch_id'],
        );
        final currentPhone = _normalizePhone(client['phone']);
        final existing = await txn.query(
          'phone_directory',
          where: 'external_id = ? AND external_branch_id = ?',
          whereArgs: [externalId, externalBranchId],
          limit: 1,
        );

        final now = DateTime.now().toIso8601String();
        final directoryData = {
          'external_id': externalId,
          'external_branch_id': externalBranchId,
          'business_name': _asText(client['business_name']),
          'client_name': _clientDisplayName(client),
          'updated_at': now,
        };

        if (existing.isEmpty) {
          await txn.insert('phone_directory', {
            ...directoryData,
            'phone': currentPhone,
            'created_at': now,
          });
          created++;
          continue;
        }

        final directoryPhone = _normalizePhone(existing.first['phone']);
        if (currentPhone.isNotEmpty &&
            directoryPhone.isNotEmpty &&
            currentPhone != directoryPhone) {
          await txn.update(
            'phone_directory',
            directoryData,
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
          conflicts++;
          continue;
        }

        final nextPhone = directoryPhone.isEmpty && currentPhone.isNotEmpty
            ? currentPhone
            : directoryPhone;
        final changed =
            nextPhone != directoryPhone ||
            directoryData['business_name'] != existing.first['business_name'] ||
            directoryData['client_name'] != existing.first['client_name'];

        if (changed) {
          await txn.update(
            'phone_directory',
            {...directoryData, 'phone': nextPhone},
            where: 'id = ?',
            whereArgs: [existing.first['id']],
          );
          updated++;
        } else {
          unchanged++;
        }
      }
    });

    return PhoneDirectoryResult(
      created: created,
      updated: updated,
      unchanged: unchanged,
      ignored: ignored,
      conflicts: conflicts,
    );
  }

  Future<List<PhoneDirectoryEntry>> getDirectoryEntries() async {
    final db = await _dbHelper.database;
    final rows = await db.rawQuery('''
      SELECT
        clients.id,
        clients.route,
        clients.frequency,
        clients.route_order,
        clients.external_id,
        clients.external_branch_id,
        clients.business_name,
        clients.client_name,
        clients.last_name_p,
        clients.last_name_m,
        clients.street,
        clients.number,
        clients.colonia,
        clients.postal_code,
        phone_directory.phone,
        clients.phone AS client_phone
      FROM phone_directory
      INNER JOIN clients
        ON clients.external_id = phone_directory.external_id
       AND IFNULL(NULLIF(TRIM(clients.external_branch_id), ''), '1') =
           phone_directory.external_branch_id
      ORDER BY
        CAST(clients.route AS INTEGER) ASC,
        CAST(clients.frequency AS INTEGER) ASC,
        CAST(clients.route_order AS INTEGER) ASC
    ''');

    return rows.map(_entryFromRow).toList(growable: false);
  }

  List<PhoneDirectoryEntry> searchEntries(
    List<PhoneDirectoryEntry> entries,
    String query,
  ) {
    return entries
        .where((entry) => entry.matches(query))
        .toList(growable: false);
  }

  Future<PhoneDirectoryEditResult> updateDirectoryClient(
    PhoneDirectoryEditInput input,
  ) async {
    final externalId = _normalizeExternalId(input.externalId);
    if (externalId == null) {
      throw Exception('El cliente no tiene ID FROG');
    }

    final externalBranchId = _normalizeExternalBranchId(input.externalBranchId);
    final db = await _dbHelper.database;
    final currentRows = await db.rawQuery(
      '''
      SELECT *
      FROM clients
      WHERE external_id = ?
      AND IFNULL(NULLIF(TRIM(external_branch_id), ''), '1') = ?
      LIMIT 1
      ''',
      [externalId, externalBranchId],
    );

    if (currentRows.isEmpty) {
      throw Exception('No se encontró el cliente actual de TA');
    }

    final currentClient = currentRows.first;
    final clientId = _asInt(currentClient['id']);
    final currentDirectory = await db.query(
      'phone_directory',
      where: 'external_id = ? AND external_branch_id = ?',
      whereArgs: [externalId, externalBranchId],
      limit: 1,
    );

    final directoryPhone = currentDirectory.isEmpty
        ? ''
        : _normalizePhone(currentDirectory.first['phone']);
    final currentClientPhone = _normalizePhone(currentClient['phone']);
    final nextPhone = _normalizePhone(input.phone);
    final phoneChangedInDirectory = nextPhone != directoryPhone;
    final phoneConflictDetected =
        directoryPhone.isNotEmpty &&
        currentClientPhone.isNotEmpty &&
        directoryPhone != currentClientPhone;

    final clientChanges = <String, dynamic>{};
    void addIfChanged(String field, String value) {
      final next = value.trim();
      if (next != _asText(currentClient[field])) {
        clientChanges[field] = next;
      }
    }

    addIfChanged('business_name', input.businessName);
    addIfChanged('client_name', input.clientName);
    addIfChanged('last_name_p', input.lastNameP);
    addIfChanged('last_name_m', input.lastNameM);
    addIfChanged('street', input.street);
    addIfChanged('number', input.number);
    addIfChanged('colonia', input.colonia);
    addIfChanged('postal_code', input.postalCode);

    if (phoneChangedInDirectory ||
        (!phoneConflictDetected && nextPhone != currentClientPhone)) {
      clientChanges['phone'] = nextPhone;
    }

    if (clientChanges.isNotEmpty) {
      await ClientService().updateClient(
        clientId,
        clientChanges,
        normalizeOrder: false,
      );
    }

    final now = DateTime.now().toIso8601String();
    final directoryData = {
      'external_id': externalId,
      'external_branch_id': externalBranchId,
      'business_name': input.businessName.trim(),
      'client_name': _formatFullName(
        input.lastNameP,
        input.lastNameM,
        input.clientName,
      ),
      'updated_at': now,
    };

    var phoneDirectoryUpdated = false;
    if (currentDirectory.isEmpty) {
      await db.insert('phone_directory', {
        ...directoryData,
        'phone': nextPhone,
        'created_at': now,
      });
      phoneDirectoryUpdated = true;
    } else {
      final existing = currentDirectory.first;
      final updates = Map<String, Object?>.from(directoryData);
      if (phoneChangedInDirectory) {
        updates['phone'] = nextPhone;
      }

      final metadataChanged =
          updates['business_name'] != existing['business_name'] ||
          updates['client_name'] != existing['client_name'] ||
          (phoneChangedInDirectory && nextPhone != directoryPhone);

      if (metadataChanged) {
        await db.update(
          'phone_directory',
          updates,
          where: 'id = ?',
          whereArgs: [existing['id']],
        );
        phoneDirectoryUpdated = true;
      }
    }

    return PhoneDirectoryEditResult(
      clientFieldsChanged: clientChanges.length,
      phoneDirectoryUpdated: phoneDirectoryUpdated,
      phoneConflictDetected: phoneConflictDetected,
    );
  }

  Future<PhoneDirectoryResult> importDirectoryToClients() async {
    final db = await _dbHelper.database;
    var restored = 0;
    var unchanged = 0;
    var ignored = 0;
    var conflicts = 0;

    await db.transaction((txn) async {
      final clients = await txn.query('clients', orderBy: 'id ASC');

      for (final client in clients) {
        final externalId = _normalizeExternalId(client['external_id']);
        if (externalId == null) {
          ignored++;
          continue;
        }

        final externalBranchId = _normalizeExternalBranchId(
          client['external_branch_id'],
        );
        final directory = await txn.query(
          'phone_directory',
          where: 'external_id = ? AND external_branch_id = ?',
          whereArgs: [externalId, externalBranchId],
          limit: 1,
        );

        if (directory.isEmpty) {
          ignored++;
          continue;
        }

        final currentPhone = _normalizePhone(client['phone']);
        final directoryPhone = _normalizePhone(directory.first['phone']);

        if (directoryPhone.isEmpty || currentPhone == directoryPhone) {
          unchanged++;
          continue;
        }

        if (currentPhone.isEmpty) {
          await txn.update(
            'clients',
            {'phone': directoryPhone},
            where: 'id = ?',
            whereArgs: [client['id']],
          );
          restored++;
          continue;
        }

        conflicts++;
      }
    });

    return PhoneDirectoryResult(
      restored: restored,
      unchanged: unchanged,
      ignored: ignored,
      conflicts: conflicts,
    );
  }

  Future<File> exportDirectory(PhoneDirectoryExportFormat format) async {
    final entries = await getDirectoryEntries();

    switch (format) {
      case PhoneDirectoryExportFormat.pdf:
        return _exportPdf(entries);
      case PhoneDirectoryExportFormat.txt:
        return _exportTxt(entries);
      case PhoneDirectoryExportFormat.csv:
        return _exportCsv(entries);
      case PhoneDirectoryExportFormat.xlsx:
        return _exportXlsx(entries);
    }
  }

  PhoneDirectoryEntry _entryFromRow(Map<String, Object?> row) {
    return PhoneDirectoryEntry(
      clientId: _asInt(row['id']),
      route: _asInt(row['route']),
      frequency: _asInt(row['frequency']),
      routeOrder: _asInt(row['route_order']),
      externalId: _asText(row['external_id']),
      externalBranchId: _normalizeExternalBranchId(row['external_branch_id']),
      businessName: _asText(row['business_name']),
      clientName: _asText(row['client_name']),
      lastNameP: _asText(row['last_name_p']),
      lastNameM: _asText(row['last_name_m']),
      clientFullName: _clientDisplayName(row),
      street: _asText(row['street']),
      number: _asText(row['number']),
      colonia: _asText(row['colonia']),
      postalCode: _asText(row['postal_code']),
      phone: _normalizePhone(row['phone']),
      clientPhone: _normalizePhone(row['client_phone']),
    );
  }

  Future<File> _exportTxt(List<PhoneDirectoryEntry> entries) async {
    final dir = await ExportHelper.getExportDir();
    final file = File('${dir.path}/${_fileName('txt')}');
    return file.writeAsString(_buildTxt(entries));
  }

  Future<File> _exportCsv(List<PhoneDirectoryEntry> entries) async {
    final dir = await ExportHelper.getExportDir();
    final file = File('${dir.path}/${_fileName('csv')}');
    final buffer = StringBuffer()
      ..writeln(
        [
          'route',
          'frequency',
          'route_order',
          'external_id',
          'external_branch_id',
          'business_name',
          'client_name',
          'street',
          'number',
          'colonia',
          'postal_code',
          'phone',
        ].join(','),
      );

    for (final entry in entries) {
      buffer.writeln(
        [
          entry.route,
          entry.frequency,
          entry.routeOrder,
          entry.externalId,
          entry.externalBranchId,
          entry.businessName,
          entry.clientFullName,
          entry.street,
          entry.number,
          entry.colonia,
          entry.postalCode,
          entry.phone,
        ].map(_csvCell).join(','),
      );
    }

    return file.writeAsString(buffer.toString());
  }

  Future<File> _exportXlsx(List<PhoneDirectoryEntry> entries) async {
    final excel = Excel.createExcel();
    final sheet = excel['Directorio'];
    excel.setDefaultSheet('Directorio');

    sheet.appendRow([
      'Ruta',
      'Frecuencia',
      'Orden',
      'ID FROG',
      'Sucursal',
      'Negocio',
      'Cliente',
      'Calle',
      'Numero',
      'Colonia',
      'Codigo postal',
      'Telefono',
    ]);

    for (final entry in entries) {
      sheet.appendRow([
        entry.route,
        entry.frequency,
        entry.routeOrder,
        entry.externalId,
        entry.externalBranchId,
        entry.businessName,
        entry.clientFullName,
        entry.street,
        entry.number,
        entry.colonia,
        entry.postalCode,
        entry.phone,
      ]);
    }

    final dir = await ExportHelper.getExportDir();
    final file = File('${dir.path}/${_fileName('xlsx')}');
    final bytes = excel.encode();
    if (bytes == null) {
      throw Exception('No se pudo generar el archivo XLSX');
    }
    return file.writeAsBytes(bytes, flush: true);
  }

  Future<File> _exportPdf(List<PhoneDirectoryEntry> entries) async {
    final document = pw.Document();
    final generatedAt = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 34),
        header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'Directorio telefonico',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            pw.Text('Registros: ${entries.length}    Generado: $generatedAt'),
            pw.Divider(),
          ],
        ),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Pagina ${context.pageNumber} de ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
        build: (_) => entries.map(_pdfEntry).toList(growable: false),
      ),
    );

    final dir = await ExportHelper.getExportDir();
    final file = File('${dir.path}/${_fileName('pdf')}');
    return file.writeAsBytes(await document.save(), flush: true);
  }

  pw.Widget _pdfEntry(PhoneDirectoryEntry entry) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 10),
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1'), width: 0.6),
        color: PdfColor.fromHex('#F8FAFC'),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Ruta ${entry.route} / Frecuencia ${entry.frequency} / Orden ${entry.routeOrder}',
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            entry.businessName.isEmpty
                ? 'Negocio sin nombre'
                : entry.businessName,
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          if (entry.clientFullName.isNotEmpty) pw.Text(entry.clientFullName),
          pw.SizedBox(height: 4),
          pw.Text('Telefono: ${entry.phone.isEmpty ? '-' : entry.phone}'),
          pw.Text('Direccion: ${entry.addressLine}'),
          pw.Text('Colonia: ${entry.colonia}    CP: ${entry.postalCode}'),
          pw.Text(
            'ID FROG: ${entry.externalId}    Sucursal: ${entry.externalBranchId}',
            style: const pw.TextStyle(fontSize: 9),
          ),
        ],
      ),
    );
  }

  String _buildTxt(List<PhoneDirectoryEntry> entries) {
    final buffer = StringBuffer()
      ..writeln('DIRECTORIO TELEFONICO')
      ..writeln('Registros: ${entries.length}')
      ..writeln(
        'Generado: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}',
      )
      ..writeln();

    for (final entry in entries) {
      buffer
        ..writeln(
          'Ruta ${entry.route} / Frecuencia ${entry.frequency} / Orden ${entry.routeOrder}',
        )
        ..writeln('Negocio: ${entry.businessName}')
        ..writeln('Cliente: ${entry.clientFullName}')
        ..writeln('Telefono: ${entry.phone.isEmpty ? '-' : entry.phone}')
        ..writeln('Direccion: ${entry.addressLine}')
        ..writeln('Colonia: ${entry.colonia}')
        ..writeln('Codigo postal: ${entry.postalCode}')
        ..writeln('ID FROG: ${entry.externalId}')
        ..writeln('Sucursal: ${entry.externalBranchId}')
        ..writeln('----------------------------------------');
    }

    return buffer.toString();
  }

  String? _normalizeExternalId(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }

  String _normalizeExternalBranchId(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return '1';
    return text;
  }

  String _normalizePhone(Object? value) {
    return _normalizePhoneValue(value);
  }

  int _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _asText(Object? value) {
    return value?.toString().trim() ?? '';
  }

  String _clientDisplayName(Map<String, Object?> client) {
    return _formatFullName(
      _asText(client['last_name_p']),
      _asText(client['last_name_m']),
      _asText(client['client_name']),
    );
  }

  String _formatFullName(String lastNameP, String lastNameM, String names) {
    return [
      lastNameP,
      lastNameM,
      names,
    ].map((value) => value.trim()).where((value) => value.isNotEmpty).join(' ');
  }

  String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    if (!text.contains(',') && !text.contains('"') && !text.contains('\n')) {
      return text;
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  String _fileName(String extension) {
    final now = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return 'directorio_telefonico_$now.$extension';
  }
}

String _normalizePhoneValue(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text == '0' ? '' : text;
}
