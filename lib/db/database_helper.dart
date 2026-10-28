import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static const int currentSchemaVersion = 22;
  static const List<String> currentCriticalTables = [
    'clients',
    'sessions',
    'points',
    'session_visits',
    'daily_route_tracking',
    'change_log',
    'sales_history',
    'daily_sales_cache',
    'phone_directory',
    'ta_client_observations',
    'ta_order_delivery_observations',
    'pending_client_coordinates',
  ];
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initDB('atlas.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: currentSchemaVersion,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  // ================= CREATE =================

  Future _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE clients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        business_name TEXT NOT NULL,
        client_name TEXT NOT NULL,
        last_name_p TEXT NOT NULL,
        last_name_m TEXT NOT NULL,

        street TEXT NOT NULL,
        street1 TEXT NOT NULL,
        street2 TEXT NOT NULL,
        postal_code TEXT NOT NULL,
        number TEXT NOT NULL,
        phone TEXT,
        colonia TEXT NOT NULL,
        route INTEGER DEFAULT 0,

        frequency INTEGER NOT NULL DEFAULT 0,

        has_fridge INTEGER DEFAULT 0,
        has_display INTEGER DEFAULT 0,
        has_cooler INTEGER DEFAULT 0,
        has_tables INTEGER DEFAULT 0,

        route_order INTEGER NOT NULL,

        external_id TEXT,
        external_branch_id TEXT,

        lat REAL NOT NULL,
        lng REAL NOT NULL,

        observations TEXT
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_client_erp_identity
      ON clients(external_id, external_branch_id)
      WHERE external_id IS NOT NULL
    ''');

    await db.execute('''
      CREATE TABLE sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        start_time TEXT,
        end_time TEXT,
        route INTEGER,
        frequency INTEGER,
        kind TEXT NOT NULL DEFAULT 'tracking'
      )
    ''');

    await db.execute('''
      CREATE TABLE points (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER,
        lat REAL,
        lng REAL,
        timestamp TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE session_visits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER NOT NULL,
        client_id INTEGER NOT NULL,
        visit_time TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE daily_route_tracking (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL,
        frequency INTEGER NOT NULL,
        client_id INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE UNIQUE INDEX idx_daily_tracking
      ON daily_route_tracking(date, frequency, client_id)
    ''');

    await _createPhoneDirectoryTable(db);
    await _createTaClientObservationsTable(db);
    await _createTaOrderDeliveryObservationsTable(db);
    await _ensurePendingClientCoordinatesSchema(db);

    await db.execute('''
      CREATE TABLE change_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_id INTEGER,
        route INTEGER,
        frequency INTEGER,
        change_type TEXT,
        old_value TEXT,
        new_value TEXT,
        created_at TEXT,
        sent_at TEXT
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_change_log_date
      ON change_log(created_at)
    ''');
    await db.execute('''
  CREATE TABLE sales_history (
    id INTEGER PRIMARY KEY AUTOINCREMENT,

    sale_date TEXT NOT NULL,

    year_month TEXT,

    customer_id INTEGER NOT NULL,
    business_name TEXT,

    product_id INTEGER NOT NULL DEFAULT 0,

    brand TEXT,
    presentation TEXT,

    commercial_product_key TEXT,

    frequency TEXT,
    route TEXT,

    requested_boxes REAL,
    sold_boxes REAL,
    difference_boxes REAL,

    import_batch_id INTEGER
  )
''');

    await db.execute('''
  CREATE INDEX idx_sales_customer
  ON sales_history(customer_id)
''');

    await db.execute('''
  CREATE INDEX idx_sales_route
  ON sales_history(route)
''');

    await db.execute('''
  CREATE INDEX idx_sales_product
  ON sales_history(commercial_product_key)
''');

    await db.execute('''
  CREATE INDEX idx_sales_date
  ON sales_history(sale_date)
''');
    await db.execute('''
  CREATE TABLE daily_sales_cache (
    id INTEGER PRIMARY KEY AUTOINCREMENT,

    sale_date TEXT NOT NULL,

    year_month TEXT,

    customer_id TEXT NOT NULL,

    business_name TEXT,

    route TEXT,

    product_code TEXT,

    brand TEXT,

    presentation TEXT,

    commercial_product_key TEXT,

    requested_units REAL DEFAULT 0,

    requested_pieces REAL DEFAULT 0,

    requested_boxes REAL DEFAULT 0,

    import_batch_id INTEGER,

    source_type TEXT
  )
''');

    await db.execute('''
  CREATE INDEX idx_daily_sales_customer
  ON daily_sales_cache(customer_id)
''');

    await db.execute('''
  CREATE INDEX idx_daily_sales_date
  ON daily_sales_cache(sale_date)
''');

    await db.execute('''
  CREATE INDEX idx_daily_sales_product
  ON daily_sales_cache(commercial_product_key)
''');
  }

  // ================= MIGRATION =================

  Future<void> _onOpen(Database db) async {
    await _ensureCriticalSchema(db);
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE sessions ADD COLUMN name TEXT');
    }

    if (oldVersion < 3) {
      await db.execute('ALTER TABLE clients ADD COLUMN business_name TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN client_name TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN last_name_p TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN last_name_m TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN street TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN street1 TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN street2 TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN postal_code TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN number TEXT');
      await db.execute('ALTER TABLE clients ADD COLUMN route_order INTEGER');
      await db.execute('ALTER TABLE clients ADD COLUMN external_id TEXT');

      await db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS idx_external_id
        ON clients(external_id)
        WHERE external_id IS NOT NULL
      ''');

      await db.execute('''
        UPDATE clients
        SET
          business_name = IFNULL(business_name, name),
          client_name = IFNULL(client_name, name),
          last_name_p = IFNULL(last_name_p, ''),
          last_name_m = IFNULL(last_name_m, ''),
          street = IFNULL(street, ''),
          street1 = IFNULL(street1, ''),
          street2 = IFNULL(street2, ''),
          postal_code = IFNULL(postal_code, ''),
          number = IFNULL(number, ''),
          colonia = IFNULL(colonia, ''),
          route_order = IFNULL(route_order, id)
      ''');
    }

    if (oldVersion < 4) {
      await db.execute('DROP INDEX IF EXISTS idx_external_id');

      await db.execute('''
        CREATE UNIQUE INDEX idx_client_branch
        ON clients(external_id, street, number, colonia)
        WHERE external_id IS NOT NULL
      ''');
    }

    if (oldVersion < 5) {
      await db.execute('ALTER TABLE sessions ADD COLUMN frequency INTEGER');

      await db.execute('''
        CREATE TABLE session_visits (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          session_id INTEGER NOT NULL,
          client_id INTEGER NOT NULL,
          visit_time TEXT NOT NULL
        )
      ''');
    }

    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE daily_route_tracking (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          date TEXT NOT NULL,
          frequency INTEGER NOT NULL,
          client_id INTEGER NOT NULL
        )
      ''');

      await db.execute('''
        CREATE UNIQUE INDEX idx_daily_tracking
        ON daily_route_tracking(date, frequency, client_id)
      ''');
    }

    if (oldVersion < 7) {
      await db.execute('ALTER TABLE clients RENAME TO clients_old');

      await db.execute('''
        CREATE TABLE clients (
          id INTEGER PRIMARY KEY AUTOINCREMENT,

          business_name TEXT NOT NULL,
          client_name TEXT NOT NULL,
          last_name_p TEXT NOT NULL,
          last_name_m TEXT NOT NULL,

          street TEXT NOT NULL,
          street1 TEXT NOT NULL,
          street2 TEXT NOT NULL,
          postal_code TEXT NOT NULL,
          number TEXT NOT NULL,
          phone TEXT,
          colonia TEXT NOT NULL,
          route INTEGER DEFAULT 0,

          frequency INTEGER NOT NULL DEFAULT 0,

          has_fridge INTEGER DEFAULT 0,
          has_display INTEGER DEFAULT 0,
          has_cooler INTEGER DEFAULT 0,
          has_tables INTEGER DEFAULT 0,

          route_order INTEGER NOT NULL,

          external_id TEXT,
          external_branch_id TEXT,

          lat REAL NOT NULL,
          lng REAL NOT NULL,

          observations TEXT
        )
      ''');

      await db.execute('''
        INSERT INTO clients (
          id,
          business_name,
          client_name,
          last_name_p,
          last_name_m,
          street,
          street1,
          street2,
          postal_code,
          number,
          phone,
          colonia,
          route,
          frequency,
          has_fridge,
          has_display,
          has_cooler,
          has_tables,
          route_order,
          external_id,
          external_branch_id,
          lat,
          lng,
          observations
        )
        SELECT
          id,
          IFNULL(business_name, ''),
          IFNULL(client_name, ''),
          IFNULL(last_name_p, ''),
          IFNULL(last_name_m, ''),
          IFNULL(street, ''),
          IFNULL(street1, ''),
          IFNULL(street2, ''),
          IFNULL(postal_code, ''),
          IFNULL(number, ''),
          IFNULL(phone, ''),
          IFNULL(colonia, ''),
          IFNULL(route, 0),
          IFNULL(frequency, 0),
          IFNULL(has_fridge, 0),
          IFNULL(has_display, 0),
          IFNULL(has_cooler, 0),
          IFNULL(has_tables, 0),
          IFNULL(route_order, id),
          external_id,
          NULL,
          IFNULL(lat, 0),
          IFNULL(lng, 0),
          observations
        FROM clients_old
      ''');

      await db.execute('DROP TABLE clients_old');

      await db.execute('''
        CREATE INDEX idx_client_erp_identity
        ON clients(external_id, external_branch_id)
        WHERE external_id IS NOT NULL
      ''');
    }

    if (oldVersion < 8) {
      await db.execute('''
        CREATE TABLE change_log (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          client_id INTEGER,
          route INTEGER,
          frequency INTEGER,
          change_type TEXT,
          old_value TEXT,
          new_value TEXT,
          created_at TEXT,
          sent_at TEXT
        )
      ''');

      await db.execute('''
        CREATE INDEX idx_change_log_date
        ON change_log(created_at)
      ''');
    }

    if (oldVersion < 9) {
      await _createSalesHistoryTable(db);
      await _createSalesHistoryIndexes(db);
    }

    if (oldVersion < 10) {
      await _ensureSalesHistoryYearMonth(db);
    }

    if (oldVersion < 11) {
      await _createDailySalesCacheTable(db);
      await _createDailySalesCacheIndexes(db);
    }

    if (oldVersion < 12) {
      await _ensureSalesHistoryProductId(db);
    }

    if (oldVersion < 14) {
      await db.execute('ALTER TABLE sessions ADD COLUMN route INTEGER');
    }

    if (oldVersion < 15) {
      await db.execute('ALTER TABLE change_log ADD COLUMN sent_at TEXT');
    }

    if (oldVersion < 16) {
      await _ensureClientErpIdentitySchema(db);
    }

    if (oldVersion < 17) {
      await _ensureClientPhoneSchema(db);
    }

    if (oldVersion < 18) {
      await _ensureSessionsKindSchema(db);
    }

    if (oldVersion < 19) {
      await _ensurePhoneDirectorySchema(db);
    }

    if (oldVersion < 20) {
      await _ensureTaClientObservationsSchema(db);
    }

    if (oldVersion < 21) {
      await _ensureTaOrderDeliveryObservationsSchema(db);
    }

    if (oldVersion < 22) {
      await _ensurePendingClientCoordinatesSchema(db);
    }

    await _ensureCriticalSchema(db);
  }

  Future<void> _ensureCriticalSchema(Database db) async {
    try {
      await _ensureSessionsContextSchema(db);
      await _ensureSessionsKindSchema(db);
      await _ensureClientPhoneSchema(db);
      await _ensureClientErpIdentitySchema(db);
      await _ensureSalesHistorySchema(db);
      await _ensureDailySalesCacheSchema(db);
      await _ensurePhoneDirectorySchema(db);
      await _ensureTaClientObservationsSchema(db);
      await _ensureTaOrderDeliveryObservationsSchema(db);
      await _ensurePendingClientCoordinatesSchema(db);
    } catch (e, stack) {
      debugPrint('Database schema repair failed: $e');
      debugPrintStack(stackTrace: stack);
      rethrow;
    }
  }

  Future<void> _ensureSessionsContextSchema(DatabaseExecutor db) async {
    final sessionsExists = await _tableExists(db, 'sessions');
    if (!sessionsExists) return;

    final hasFrequency = await _columnExists(db, 'sessions', 'frequency');
    if (!hasFrequency) {
      await db.execute('ALTER TABLE sessions ADD COLUMN frequency INTEGER');
    }

    final hasRoute = await _columnExists(db, 'sessions', 'route');
    if (!hasRoute) {
      await db.execute('ALTER TABLE sessions ADD COLUMN route INTEGER');
    }
  }

  Future<void> _ensureSessionsKindSchema(DatabaseExecutor db) async {
    final sessionsExists = await _tableExists(db, 'sessions');
    if (!sessionsExists) return;

    final hasKind = await _columnExists(db, 'sessions', 'kind');
    if (!hasKind) {
      await db.execute(
        "ALTER TABLE sessions ADD COLUMN kind TEXT NOT NULL DEFAULT 'tracking'",
      );
    }

    await db.execute('''
      UPDATE sessions
      SET kind = 'tracking'
      WHERE kind IS NULL OR TRIM(kind) = ''
    ''');

    final sessionVisitsExists = await _tableExists(db, 'session_visits');
    if (sessionVisitsExists) {
      await db.execute('''
        UPDATE sessions
        SET kind = 'guide'
        WHERE kind = 'tracking'
          AND name LIKE 'Importado %'
          AND NOT EXISTS (
            SELECT 1
            FROM session_visits
            WHERE session_visits.session_id = sessions.id
          )
      ''');
    } else {
      await db.execute('''
        UPDATE sessions
        SET kind = 'guide'
        WHERE kind = 'tracking'
          AND name LIKE 'Importado %'
      ''');
    }
  }

  Future<void> _ensureClientErpIdentitySchema(DatabaseExecutor db) async {
    final clientsExists = await _tableExists(db, 'clients');
    if (!clientsExists) return;

    final hasExternalBranchId = await _columnExists(
      db,
      'clients',
      'external_branch_id',
    );

    if (!hasExternalBranchId) {
      await db.execute(
        'ALTER TABLE clients ADD COLUMN external_branch_id TEXT',
      );
    }

    await db.execute('DROP INDEX IF EXISTS idx_client_branch');
    await db.execute('DROP INDEX IF EXISTS idx_external_id');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_client_erp_identity
      ON clients(external_id, external_branch_id)
      WHERE external_id IS NOT NULL
    ''');
  }

  Future<void> _ensureClientPhoneSchema(DatabaseExecutor db) async {
    final clientsExists = await _tableExists(db, 'clients');
    if (!clientsExists) return;

    final hasPhone = await _columnExists(db, 'clients', 'phone');
    if (!hasPhone) {
      await db.execute('ALTER TABLE clients ADD COLUMN phone TEXT');
    }
  }

  Future<void> _ensurePhoneDirectorySchema(DatabaseExecutor db) async {
    final exists = await _tableExists(db, 'phone_directory');
    if (!exists) {
      await _createPhoneDirectoryTable(db);
      return;
    }

    final requiredColumns = <String, String>{
      'external_id': 'TEXT',
      'external_branch_id': 'TEXT',
      'business_name': 'TEXT',
      'client_name': 'TEXT',
      'phone': 'TEXT',
      'created_at': 'TEXT',
      'updated_at': 'TEXT',
    };

    for (final entry in requiredColumns.entries) {
      final hasColumn = await _columnExists(db, 'phone_directory', entry.key);
      if (!hasColumn) {
        await db.execute(
          'ALTER TABLE phone_directory ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }

    await _createPhoneDirectoryIndexes(db);
  }

  Future<void> _ensureTaClientObservationsSchema(DatabaseExecutor db) async {
    final exists = await _tableExists(db, 'ta_client_observations');
    if (!exists) {
      await _createTaClientObservationsTable(db);
      return;
    }

    final requiredColumns = <String, String>{
      'external_id': 'TEXT',
      'external_branch_id': 'TEXT',
      'observation': 'TEXT',
      'created_at': 'TEXT',
      'updated_at': 'TEXT',
    };

    for (final entry in requiredColumns.entries) {
      final hasColumn = await _columnExists(
        db,
        'ta_client_observations',
        entry.key,
      );
      if (!hasColumn) {
        await db.execute(
          'ALTER TABLE ta_client_observations ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }

    await _createTaClientObservationsIndexes(db);
  }

  Future<void> _ensureTaOrderDeliveryObservationsSchema(
    DatabaseExecutor db,
  ) async {
    final exists = await _tableExists(db, 'ta_order_delivery_observations');
    if (!exists) {
      await _createTaOrderDeliveryObservationsTable(db);
      return;
    }

    final requiredColumns = <String, String>{
      'order_series': 'TEXT',
      'order_folio': 'INTEGER',
      'visit_folio': 'INTEGER',
      'external_id': 'TEXT',
      'external_branch_id': 'TEXT',
      'route': 'INTEGER',
      'frequency': 'INTEGER',
      'observation': 'TEXT',
      'created_at': 'TEXT',
      'updated_at': 'TEXT',
    };

    for (final entry in requiredColumns.entries) {
      final hasColumn = await _columnExists(
        db,
        'ta_order_delivery_observations',
        entry.key,
      );
      if (!hasColumn) {
        await db.execute(
          'ALTER TABLE ta_order_delivery_observations ADD COLUMN ${entry.key} ${entry.value}',
        );
      }
    }

    await _createTaOrderDeliveryObservationsIndexes(db);
  }

  Future<void> _ensureSalesHistorySchema(DatabaseExecutor db) async {
    final salesHistoryExists = await _tableExists(db, 'sales_history');

    if (!salesHistoryExists) {
      await _createSalesHistoryTable(db);
    }

    await _ensureSalesHistoryYearMonth(db);
    await _ensureSalesHistoryProductId(db);
    await db.execute('''
      UPDATE sales_history
      SET product_id = 0
      WHERE product_id IS NULL
    ''');
    await _createSalesHistoryIndexes(db);
  }

  Future<void> _ensureDailySalesCacheSchema(DatabaseExecutor db) async {
    final dailySalesCacheExists = await _tableExists(db, 'daily_sales_cache');

    if (!dailySalesCacheExists) {
      await _createDailySalesCacheTable(db);
    }

    await _createDailySalesCacheIndexes(db);
  }

  Future<void> _ensureSalesHistoryYearMonth(DatabaseExecutor db) async {
    final hasYearMonth = await _columnExists(db, 'sales_history', 'year_month');

    if (!hasYearMonth) {
      await db.execute('''
        ALTER TABLE sales_history
        ADD COLUMN year_month TEXT
      ''');
    }
  }

  Future<void> _ensureSalesHistoryProductId(DatabaseExecutor db) async {
    final hasProductId = await _columnExists(db, 'sales_history', 'product_id');

    if (!hasProductId) {
      await db.execute('''
        ALTER TABLE sales_history
        ADD COLUMN product_id INTEGER NOT NULL DEFAULT 0
      ''');
    }
  }

  Future<void> _createSalesHistoryTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sales_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sale_date TEXT NOT NULL,

        year_month TEXT,

        customer_id INTEGER NOT NULL,
        business_name TEXT,

        product_id INTEGER NOT NULL DEFAULT 0,

        brand TEXT,
        presentation TEXT,

        commercial_product_key TEXT,

        frequency TEXT,
        route TEXT,

        requested_boxes REAL,
        sold_boxes REAL,
        difference_boxes REAL,

        import_batch_id INTEGER
      )
    ''');
  }

  Future<void> _createSalesHistoryIndexes(DatabaseExecutor db) async {
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sales_customer
      ON sales_history(customer_id)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sales_route
      ON sales_history(route)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sales_product
      ON sales_history(commercial_product_key)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sales_date
      ON sales_history(sale_date)
    ''');
  }

  Future<void> _createDailySalesCacheTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS daily_sales_cache (
        id INTEGER PRIMARY KEY AUTOINCREMENT,

        sale_date TEXT NOT NULL,

        year_month TEXT,

        customer_id TEXT NOT NULL,

        business_name TEXT,

        route TEXT,

        product_code TEXT,

        brand TEXT,

        presentation TEXT,

        commercial_product_key TEXT,

        requested_units REAL DEFAULT 0,

        requested_pieces REAL DEFAULT 0,

        requested_boxes REAL DEFAULT 0,

        import_batch_id INTEGER,

        source_type TEXT
      )
    ''');
  }

  Future<void> _createDailySalesCacheIndexes(DatabaseExecutor db) async {
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_daily_sales_customer
      ON daily_sales_cache(customer_id)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_daily_sales_date
      ON daily_sales_cache(sale_date)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_daily_sales_product
      ON daily_sales_cache(commercial_product_key)
    ''');
  }

  Future<void> _createPhoneDirectoryTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS phone_directory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        external_id TEXT NOT NULL,
        external_branch_id TEXT NOT NULL,
        business_name TEXT,
        client_name TEXT,
        phone TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(external_id, external_branch_id)
      )
    ''');

    await _createPhoneDirectoryIndexes(db);
  }

  Future<void> _createPhoneDirectoryIndexes(DatabaseExecutor db) async {
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_phone_directory_erp_identity
      ON phone_directory(external_id, external_branch_id)
    ''');
  }

  Future<void> _createTaClientObservationsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ta_client_observations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        external_id TEXT NOT NULL,
        external_branch_id TEXT NOT NULL,
        observation TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(external_id, external_branch_id)
      )
    ''');

    await _createTaClientObservationsIndexes(db);
  }

  Future<void> _createTaClientObservationsIndexes(DatabaseExecutor db) async {
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_ta_client_observations_erp_identity
      ON ta_client_observations(external_id, external_branch_id)
    ''');
  }

  Future<void> _createTaOrderDeliveryObservationsTable(
    DatabaseExecutor db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ta_order_delivery_observations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_series TEXT NOT NULL,
        order_folio INTEGER NOT NULL,
        visit_folio INTEGER NOT NULL,
        external_id TEXT NOT NULL,
        external_branch_id TEXT NOT NULL,
        route INTEGER,
        frequency INTEGER,
        observation TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE(order_series, order_folio, visit_folio)
      )
    ''');

    await _createTaOrderDeliveryObservationsIndexes(db);
  }

  Future<void> _createTaOrderDeliveryObservationsIndexes(
    DatabaseExecutor db,
  ) async {
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_ta_order_delivery_observations_order
      ON ta_order_delivery_observations(order_series, order_folio, visit_folio)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_ta_order_delivery_observations_client
      ON ta_order_delivery_observations(external_id, external_branch_id)
    ''');
  }

  Future<void> _ensurePendingClientCoordinatesSchema(
    DatabaseExecutor db,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_client_coordinates (
        client_id INTEGER PRIMARY KEY,
        external_id TEXT NOT NULL,
        external_branch_id TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        captured_at TEXT NOT NULL,
        confirmed_at TEXT,
        FOREIGN KEY(client_id) REFERENCES clients(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_pending_client_coordinates_identity
      ON pending_client_coordinates(external_id, external_branch_id, status)
    ''');
  }

  Future<bool> _tableExists(DatabaseExecutor db, String tableName) async {
    final result = await db.rawQuery(
      '''
      SELECT name
      FROM sqlite_master
      WHERE type = 'table'
      AND name = ?
      ''',
      [tableName],
    );

    return result.isNotEmpty;
  }

  Future<bool> _columnExists(
    DatabaseExecutor db,
    String tableName,
    String columnName,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($tableName)');

    for (final column in columns) {
      if (column['name']?.toString() == columnName) {
        return true;
      }
    }

    return false;
  }

  // ================= RESET DATABASE =================

  Future<void> resetDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
  // ================= LIMPIAR VISITAS DEL DÍA =================

  Future<void> clearDailyTracking() async {
    final db = await database;

    await db.delete('daily_route_tracking');
  }
}
