import 'commercial_data_access.dart';

class OperationalDateResolver {
  const OperationalDateResolver();

  static const parameterTable = 'SYS_PARAMETROS';
  static const dateColumnCandidates = [
    'SYSPAR_FECHA_OPE',
    'SYSPAR_FECHA_OPERACION',
    'SYSPAR_FECHAOPERACION',
    'SYSPAR_FECHA',
    'SYSPAR_HORARIO_INI',
  ];

  Future<DateTime> resolveFromCommercialData(
    CommercialDynamicDataReader dataAccess,
    DateTime fallback,
  ) async {
    final columns = await _columns(dataAccess);
    final dateColumn = dateColumnCandidates.firstWhere(
      columns.contains,
      orElse: () => '',
    );
    if (dateColumn.isEmpty) return fallback;

    final rows = await dataAccess.selectRows('''
SELECT $dateColumn
FROM $parameterTable
LIMIT 1
''');
    if (rows.isEmpty) return fallback;

    return parseDate(rows.first[dateColumn]) ?? fallback;
  }

  static DateTime? parseDate(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return null;
    return DateTime.tryParse(text) ??
        DateTime.tryParse(text.replaceFirst(' ', 'T'));
  }

  Future<Set<String>> _columns(CommercialDynamicDataReader dataAccess) async {
    final rows = await dataAccess.selectRows(
      '''
SELECT sql
FROM sqlite_master
WHERE type = 'table'
  AND name = ?
LIMIT 1
''',
      const [parameterTable],
    );
    if (rows.isEmpty) return const {};
    return _parseCreateTableColumns(rows.first['sql']?.toString() ?? '');
  }

  Set<String> _parseCreateTableColumns(String createStatement) {
    final openIndex = createStatement.indexOf('(');
    final closeIndex = createStatement.lastIndexOf(')');
    if (openIndex < 0 || closeIndex <= openIndex) return const {};

    final body = createStatement.substring(openIndex + 1, closeIndex);
    final columns = <String>{};
    for (final definition in body.split(',')) {
      final trimmed = definition.trim();
      if (trimmed.isEmpty) continue;

      final name = trimmed.split(RegExp(r'\s+')).first.trim();
      final normalized = name.replaceAll('"', '').replaceAll('`', '');
      if (normalized.isEmpty || _isTableConstraint(normalized)) continue;
      columns.add(normalized);
    }
    return Set<String>.unmodifiable(columns);
  }

  bool _isTableConstraint(String token) {
    final upper = token.toUpperCase();
    return upper == 'PRIMARY' ||
        upper == 'FOREIGN' ||
        upper == 'UNIQUE' ||
        upper == 'CHECK' ||
        upper == 'CONSTRAINT';
  }
}
