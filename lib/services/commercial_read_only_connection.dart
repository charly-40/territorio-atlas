import 'package:sqflite/sqflite.dart';

import 'commercial_database_validator.dart';

class CommercialReadOnlyConnectionException implements Exception {
  final String message;

  const CommercialReadOnlyConnectionException(this.message);

  @override
  String toString() => message;
}

class CommercialReadOnlyConnection {
  final CommercialDatabaseValidationResult validation;
  Database? _database;
  var _closed = false;

  CommercialReadOnlyConnection._(this.validation);

  String get path {
    final validatedPath = validation.path;
    if (validatedPath == null || validatedPath.isEmpty) {
      throw const CommercialReadOnlyConnectionException(
        'La validacion comercial no contiene una ruta de BD.',
      );
    }
    return validatedPath;
  }

  bool get isOpen => _database?.isOpen ?? false;

  static Future<CommercialReadOnlyConnection> open(
    CommercialDatabaseValidationResult validation,
  ) async {
    if (!validation.isValid || validation.path == null) {
      throw CommercialReadOnlyConnectionException(
        'La conexion comercial requiere una validacion exitosa.',
      );
    }

    final connection = CommercialReadOnlyConnection._(validation);
    await connection._open();
    return connection;
  }

  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    final db = _requireOpenDatabase();
    _validateSelectStatement(sql);
    return db.rawQuery(sql, arguments);
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    _closed = true;
    await db?.close();
  }

  Future<T> use<T>(
    Future<T> Function(CommercialReadOnlyConnection connection) action,
  ) async {
    try {
      return await action(this);
    } finally {
      await close();
    }
  }

  Future<void> _open() async {
    if (_closed) {
      throw const CommercialReadOnlyConnectionException(
        'La conexion comercial ya fue cerrada.',
      );
    }
    if (isOpen) return;

    _database = await openDatabase(path, readOnly: true, singleInstance: false);
  }

  Database _requireOpenDatabase() {
    final db = _database;
    if (_closed || db == null || !db.isOpen) {
      throw const CommercialReadOnlyConnectionException(
        'La conexion comercial read-only no esta abierta.',
      );
    }
    return db;
  }

  void _validateSelectStatement(String sql) {
    final normalized = sql.trimLeft().toLowerCase();
    if (!normalized.startsWith('select')) {
      throw const CommercialReadOnlyConnectionException(
        'CommercialReadOnlyConnection solo permite consultas SELECT.',
      );
    }

    final forbiddenPattern = RegExp(
      r'\b(insert|update|delete|create|drop|alter|vacuum|reindex|replace|attach|detach|pragma)\b',
      caseSensitive: false,
    );
    if (forbiddenPattern.hasMatch(sql)) {
      throw const CommercialReadOnlyConnectionException(
        'La consulta contiene una operacion no permitida en modo read-only.',
      );
    }
  }
}
