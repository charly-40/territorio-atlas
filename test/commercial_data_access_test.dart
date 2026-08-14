import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_osm/services/commercial_data_access.dart';
import 'package:tracker_osm/services/commercial_database_validator.dart';
import 'package:tracker_osm/services/commercial_read_only_connection.dart';

void main() {
  group('CommercialDataAccess', () {
    late Directory tempRoot;
    late CommercialReadOnlyConnection connection;
    late CommercialDataAccess dataAccess;

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('froid_data_access_');
      final validation = await _createCommercialDatabase(tempRoot.path);
      connection = await CommercialReadOnlyConnection.open(validation);
      dataAccess = CommercialDataAccess(connection);
    });

    tearDown(() async {
      await connection.close();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('getClientAddress devuelve cliente direccion encontrado', () async {
      final client = await dataAccess.getClientAddress(
        clientCode: 'C001',
        addressCode: 'D001',
      );

      expect(client, isNotNull);
      expect(client!.clientCode, 'C001');
      expect(client.addressCode, 'D001');
      expect(client.priceListCode, 'L001');
      expect(client.portfolioCode, 'P001');
      expect(client.priorityPortfolioCode, 'PPRI');
      expect(client.creditDays, 15);
      expect(client.creditLimit, 2500.5);
      expect(client.postalCode, '22000');
    });

    test('getClientAddress devuelve null si no existe', () async {
      final client = await dataAccess.getClientAddress(
        clientCode: 'C999',
        addressCode: 'D999',
      );

      expect(client, isNull);
    });

    test('getClientTaxes devuelve impuestos del cliente', () async {
      final taxes = await dataAccess.getClientTaxes(clientCode: 'C001');

      expect(taxes, hasLength(2));
      expect(taxes.first.taxCode, 'IVA');
      expect(taxes.first.taxType, 'TASA');
      expect(taxes.first.percentage, 16);
    });

    test('getProduct devuelve producto encontrado', () async {
      final product = await dataAccess.getProduct(productCode: 'PR001');

      expect(product, isNotNull);
      expect(product!.productCode, 'PR001');
      expect(product.fields['PRODUC_DESCRIPCION'], 'Producto 1');
    });

    test('getProduct devuelve null si no existe', () async {
      final product = await dataAccess.getProduct(productCode: 'PR999');

      expect(product, isNull);
    });

    test('getProductMultiples devuelve multiplos del producto', () async {
      final multiples = await dataAccess.getProductMultiples(
        productCode: 'PR001',
      );

      expect(multiples, hasLength(2));
      expect(multiples.first.unitCode, 'CJ');
      expect(multiples.first.multiplier, 24);
      expect(multiples.first.piecesPerUnit, 24);
    });

    test('isProductInPortfolio distingue pertenencia a portafolio', () async {
      final exists = await dataAccess.isProductInPortfolio(
        portfolioCode: 'P001',
        productCode: 'PR001',
      );
      final missing = await dataAccess.isProductInPortfolio(
        portfolioCode: 'P001',
        productCode: 'PR999',
      );

      expect(exists, isTrue);
      expect(missing, isFalse);
    });

    test(
      'getPrice devuelve precio vigente por lista producto unidad y fecha',
      () async {
        final price = await dataAccess.getPrice(
          priceListCode: 'L001',
          productCode: 'PR001',
          unitCode: 'CJ',
          deliveryDate: '2026-08-13',
        );

        expect(price, isNotNull);
        expect(price!.priceListCode, 'L001');
        expect(price.productCode, 'PR001');
        expect(price.unitCode, 'CJ');
        expect(price.price, 100.5);
        expect(price.startDate, '2026-08-01');
        expect(price.endDate, '2026-08-31');
        expect(price.aiDiListFlag, 1);
      },
    );

    test('getPrice devuelve null si la fecha esta fuera de vigencia', () async {
      final price = await dataAccess.getPrice(
        priceListCode: 'L001',
        productCode: 'PR001',
        unitCode: 'CJ',
        deliveryDate: '2026-09-01',
      );

      expect(price, isNull);
    });

    test('getPrice devuelve null si no existe precio', () async {
      final price = await dataAccess.getPrice(
        priceListCode: 'L999',
        productCode: 'PR001',
        unitCode: 'CJ',
        deliveryDate: '2026-08-13',
      );

      expect(price, isNull);
    });
  });
}

Future<CommercialDatabaseValidationResult> _createCommercialDatabase(
  String storageRoot,
) async {
  final path = p.join(storageRoot, 'FROID_40640201_40640201.db');
  final db = await openDatabase(path, singleInstance: false);
  try {
    await db.execute('''
CREATE TABLE CTE_CLIENTE (
  CTECLI_CODIGO_K TEXT,
  CTEDIR_CODIGO_K TEXT,
  VTAPRL_CODIGO_K TEXT,
  CFGPTF_CODIGO_K TEXT,
  CFGPTF_CODIGO_K_PRI TEXT,
  CFGPTF_CODIGO_KPRE TEXT,
  CFGPTF_CODIGO_K_PRIPRE TEXT,
  CFGPTF_CODIGO_KPSUG TEXT,
  CFGPTF_CODIGO_K_PRIPSUG TEXT,
  CTECAN_CODIGO_K TEXT,
  CTETPO_CODIGO_K TEXT,
  CTECLI_DIASCREDITO INTEGER,
  CTECLI_LIMITECREDI REAL,
  CTEGPO_DESCUENTO TEXT,
  CTECLI_EXENTO INTEGER,
  CTECLI_MANEJACARGOS INTEGER,
  CTECLI_DSCANTIMP INTEGER,
  CTECLI_DESGLOSAIEPS INTEGER,
  CTEDIR_IVAFRONTERA INTEGER,
  CTEDIR_CP TEXT
)
''');
    await db.execute('''
CREATE TABLE CTE_IMPUESTO (
  CTECLI_CODIGO_K TEXT,
  CFGIMP_CODIGO_K TEXT,
  CFGIMP_TIPO TEXT,
  CFGIMP_PORCENTAJE REAL
)
''');
    await db.execute('''
CREATE TABLE PRO_PRODUCTO (
  PRODUC_CODIGO_K TEXT,
  PRODUC_DESCRIPCION TEXT
)
''');
    await db.execute('''
CREATE TABLE PRO_MULTIPLO (
  PRODUC_CODIGO_K TEXT,
  PROUND_CODIGO_K TEXT,
  PROMUL_MULTIPLICA REAL,
  PROMUL_PESO REAL,
  PROMUL_BLOQUEAMODIF_FRACC INTEGER,
  PRODUC_PZAXUND REAL
)
''');
    await db.execute('''
CREATE TABLE PRO_PORTAFOLIO (
  CFGPTF_CODIGO_K TEXT,
  PRODUC_CODIGO_K TEXT
)
''');
    await db.execute('''
CREATE TABLE VTA_PRECIODET (
  VTAPRL_CODIGO_K TEXT,
  PRODUC_CODIGO_K TEXT,
  PROUND_CODIGO_K TEXT,
  VTAPRE_PRECIO REAL,
  VTAPRE_FECHAINI TEXT,
  VTAPRE_FECHAFIN TEXT,
  VTAPRL_LISTAAIODI INTEGER
)
''');

    await db.insert('CTE_CLIENTE', {
      'CTECLI_CODIGO_K': 'C001',
      'CTEDIR_CODIGO_K': 'D001',
      'VTAPRL_CODIGO_K': 'L001',
      'CFGPTF_CODIGO_K': 'P001',
      'CFGPTF_CODIGO_K_PRI': 'PPRI',
      'CFGPTF_CODIGO_KPRE': 'PPRE',
      'CFGPTF_CODIGO_K_PRIPRE': 'PPRIPRE',
      'CFGPTF_CODIGO_KPSUG': 'PSUG',
      'CFGPTF_CODIGO_K_PRIPSUG': 'PPRISUG',
      'CTECAN_CODIGO_K': 'CAN',
      'CTETPO_CODIGO_K': 'TIPO',
      'CTECLI_DIASCREDITO': 15,
      'CTECLI_LIMITECREDI': 2500.5,
      'CTEGPO_DESCUENTO': 'G01',
      'CTECLI_EXENTO': 0,
      'CTECLI_MANEJACARGOS': 1,
      'CTECLI_DSCANTIMP': 1,
      'CTECLI_DESGLOSAIEPS': 0,
      'CTEDIR_IVAFRONTERA': 1,
      'CTEDIR_CP': '22000',
    });
    await db.insert('CTE_IMPUESTO', {
      'CTECLI_CODIGO_K': 'C001',
      'CFGIMP_CODIGO_K': 'IVA',
      'CFGIMP_TIPO': 'TASA',
      'CFGIMP_PORCENTAJE': 16,
    });
    await db.insert('CTE_IMPUESTO', {
      'CTECLI_CODIGO_K': 'C001',
      'CFGIMP_CODIGO_K': 'IEPS',
      'CFGIMP_TIPO': 'TASA',
      'CFGIMP_PORCENTAJE': 8,
    });
    await db.insert('PRO_PRODUCTO', {
      'PRODUC_CODIGO_K': 'PR001',
      'PRODUC_DESCRIPCION': 'Producto 1',
    });
    await db.insert('PRO_MULTIPLO', {
      'PRODUC_CODIGO_K': 'PR001',
      'PROUND_CODIGO_K': 'CJ',
      'PROMUL_MULTIPLICA': 24,
      'PROMUL_PESO': 10,
      'PROMUL_BLOQUEAMODIF_FRACC': 1,
      'PRODUC_PZAXUND': 24,
    });
    await db.insert('PRO_MULTIPLO', {
      'PRODUC_CODIGO_K': 'PR001',
      'PROUND_CODIGO_K': 'PZ',
      'PROMUL_MULTIPLICA': 1,
      'PROMUL_PESO': 0.5,
      'PROMUL_BLOQUEAMODIF_FRACC': 0,
      'PRODUC_PZAXUND': 1,
    });
    await db.insert('PRO_PORTAFOLIO', {
      'CFGPTF_CODIGO_K': 'P001',
      'PRODUC_CODIGO_K': 'PR001',
    });
    await db.insert('VTA_PRECIODET', {
      'VTAPRL_CODIGO_K': 'L001',
      'PRODUC_CODIGO_K': 'PR001',
      'PROUND_CODIGO_K': 'CJ',
      'VTAPRE_PRECIO': 100.5,
      'VTAPRE_FECHAINI': '2026-08-01',
      'VTAPRE_FECHAFIN': '2026-08-31',
      'VTAPRL_LISTAAIODI': 1,
    });
  } finally {
    await db.close();
  }

  return CommercialDatabaseValidationResult.valid(
    expectedFileName: 'FROID_40640201_40640201.db',
    path: path,
    integrityCheckResult: 'ok',
    detectedTables: CommercialDatabaseValidator.fundamentalOperationalTables,
    fundamentalTablesDetected:
        CommercialDatabaseValidator.fundamentalOperationalTables,
    auxiliaryTablesDetected: const [],
    missingFundamentalTables: const [],
  );
}
