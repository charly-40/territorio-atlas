import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_osm/controllers/edit_client_controller.dart';
import 'package:tracker_osm/controllers/map_screen_controller.dart';
import 'package:tracker_osm/dao/session_dao.dart';
import 'package:tracker_osm/db/database_helper.dart';
import 'package:tracker_osm/license/license_repository.dart';
import 'package:tracker_osm/license/license_service.dart';
import 'package:tracker_osm/screens/select_operation_screen.dart';
import 'package:tracker_osm/services/client_service.dart';
import 'package:tracker_osm/services/phone_directory_service.dart';
import 'package:tracker_osm/widgets/client_marker_layer.dart';

class FakeLicenseService extends LicenseService {
  FakeLicenseService() : super(LicenseRepository(''));

  @override
  Future<LicenseStatus> getStatus() async => LicenseStatus.notActivated;

  @override
  Future<int> getTrialCount() async => 0;

  @override
  Future<String> getDeviceId() async => 'FAKE_DEVICE_ID_1234';

  @override
  Future<bool> activate(String token) async => false;
}

Future<void> _clearDatabase() async {
  final db = await DatabaseHelper.instance.database;
  await db.delete('session_visits');
  await db.delete('points');
  await db.delete('daily_route_tracking');
  await db.delete('change_log');
  await db.delete('phone_directory');
  await db.delete('sessions');
  await db.delete('clients');
}

Future<int> _insertFollowClient({
  required int route,
  required int frequency,
  String externalId = 'ERP-FOLLOW',
}) async {
  final db = await DatabaseHelper.instance.database;
  return await db.insert('clients', {
    'business_name': 'Negocio seguimiento',
    'client_name': 'Cliente seguimiento',
    'last_name_p': 'P',
    'last_name_m': 'M',
    'street': 'Calle seguimiento',
    'street1': '',
    'street2': '',
    'postal_code': '00000',
    'number': '1',
    'colonia': 'Centro',
    'route': route,
    'frequency': frequency,
    'has_fridge': 0,
    'has_display': 0,
    'has_cooler': 0,
    'has_tables': 0,
    'route_order': 1,
    'external_id': externalId,
    'lat': 19.0,
    'lng': -99.0,
    'observations': 'obs seguimiento',
  });
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await _clearDatabase();
  });

  setUp(() async {
    await _clearDatabase();
  });

  test(
    'importClients actualiza un cliente existente por external_id aunque cambie la dirección',
    () async {
      final db = await DatabaseHelper.instance.database;
      final clientId = await db.insert('clients', {
        'business_name': 'Negocio original',
        'client_name': 'Cliente original',
        'last_name_p': 'P',
        'last_name_m': 'M',
        'street': 'Calle vieja',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '10',
        'colonia': 'Colonia vieja',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-100',
        'lat': 19.0,
        'lng': -99.0,
        'observations': 'obs original',
      });

      final result = await ClientService().importClients([
        {
          'external_id': 'ERP-100',
          'business_name': 'Negocio actualizado',
          'client_name': 'Cliente actualizado',
          'last_name_p': 'P',
          'last_name_m': 'M',
          'street': 'Calle nueva',
          'street1': '',
          'street2': '',
          'postal_code': '11111',
          'number': '20',
          'colonia': 'Colonia nueva',
          'route': 3,
          'frequency': 1,
          'route_order': 2,
          'lat': 19.2,
          'lng': -99.2,
          'observations': 'obs actualizado',
        },
      ]);

      expect(result['inserted'], 0);
      expect(result['updated'], 1);

      final clients = await db.query(
        'clients',
        where: 'external_id = ?',
        whereArgs: ['ERP-100'],
      );

      expect(clients.length, 1);
      expect(clients.first['id'], clientId);
      expect(clients.first['street'], 'Calle nueva');
      expect(clients.first['business_name'], 'Negocio actualizado');
    },
  );

  test(
    'importClients no borra telefono existente cuando el refresco trae telefono vacio',
    () async {
      final db = await DatabaseHelper.instance.database;
      final clientId = await db.insert('clients', {
        'business_name': 'Negocio original',
        'client_name': 'Cliente original',
        'last_name_p': 'P',
        'last_name_m': 'M',
        'street': 'Calle vieja',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '10',
        'phone': '7711234567',
        'colonia': 'Colonia vieja',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-PHONE',
        'external_branch_id': 'BR-1',
        'lat': 19.0,
        'lng': -99.0,
        'observations': 'obs original',
      });

      await ClientService().importClients([
        {
          'external_id': 'ERP-PHONE',
          'external_branch_id': 'BR-1',
          'business_name': 'Negocio actualizado',
          'client_name': 'Cliente actualizado',
          'last_name_p': 'P',
          'last_name_m': 'M',
          'street': 'Calle nueva',
          'street1': '',
          'street2': '',
          'postal_code': '11111',
          'number': '20',
          'phone': '',
          'colonia': 'Colonia nueva',
          'route': 1,
          'frequency': 2,
          'route_order': 2,
          'lat': 19.2,
          'lng': -99.2,
          'observations': 'obs actualizado',
        },
      ]);

      final saved = (await db.query(
        'clients',
        where: 'id = ?',
        whereArgs: [clientId],
        limit: 1,
      )).single;
      expect(saved['phone'], '7711234567');
      expect(saved['business_name'], 'Negocio actualizado');
    },
  );

  test(
    'Directorio telefonico guarda por external_id y external_branch_id sin cruzar sucursales',
    () async {
      final db = await DatabaseHelper.instance.database;
      await db.insert('clients', {
        'business_name': 'Sucursal A',
        'client_name': 'Cliente',
        'last_name_p': 'A',
        'last_name_m': '',
        'street': 'Calle A',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '1',
        'phone': '111',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': '483445',
        'external_branch_id': '50HO6',
        'lat': 19.0,
        'lng': -99.0,
        'observations': '',
      });
      await db.insert('clients', {
        'business_name': 'Sucursal B',
        'client_name': 'Cliente',
        'last_name_p': 'B',
        'last_name_m': '',
        'street': 'Calle B',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '2',
        'phone': '222',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 2,
        'external_id': '483445',
        'external_branch_id': '50TPL',
        'lat': 19.1,
        'lng': -99.1,
        'observations': '',
      });

      final result = await PhoneDirectoryService().createOrUpdateDirectory();

      expect(result.created, 2);
      final directory = await db.query(
        'phone_directory',
        orderBy: 'external_branch_id ASC',
      );
      expect(directory.length, 2);
      expect(directory.map((row) => row['external_branch_id']).toSet(), {
        '50HO6',
        '50TPL',
      });
      expect(directory.map((row) => row['phone']).toSet(), {'111', '222'});
    },
  );

  test(
    'Directorio telefonico no borra telefono guardado cuando TA queda vacio',
    () async {
      final db = await DatabaseHelper.instance.database;
      await db.insert('clients', {
        'business_name': 'Negocio',
        'client_name': 'Cliente',
        'last_name_p': 'P',
        'last_name_m': '',
        'street': 'Calle',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '1',
        'phone': '555',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-DIR',
        'external_branch_id': '1',
        'lat': 19.0,
        'lng': -99.0,
        'observations': '',
      });

      await PhoneDirectoryService().createOrUpdateDirectory();
      await db.update(
        'clients',
        {'phone': ''},
        where: 'external_id = ? AND external_branch_id = ?',
        whereArgs: ['ERP-DIR', '1'],
      );

      final result = await PhoneDirectoryService().createOrUpdateDirectory();
      final directory = (await db.query(
        'phone_directory',
        where: 'external_id = ? AND external_branch_id = ?',
        whereArgs: ['ERP-DIR', '1'],
        limit: 1,
      )).single;

      expect(result.conflicts, 0);
      expect(directory['phone'], '555');
    },
  );

  test(
    'Importar directorio restaura telefono solo cuando TA esta vacio',
    () async {
      final db = await DatabaseHelper.instance.database;
      final clientId = await db.insert('clients', {
        'business_name': 'Negocio',
        'client_name': 'Cliente',
        'last_name_p': 'P',
        'last_name_m': '',
        'street': 'Calle',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '1',
        'phone': '',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-RESTORE',
        'external_branch_id': '1',
        'lat': 19.0,
        'lng': -99.0,
        'observations': '',
      });
      await db.insert('phone_directory', {
        'external_id': 'ERP-RESTORE',
        'external_branch_id': '1',
        'business_name': 'Negocio',
        'client_name': 'Cliente P',
        'phone': '999',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      final result = await PhoneDirectoryService().importDirectoryToClients();

      final saved = (await db.query(
        'clients',
        where: 'id = ?',
        whereArgs: [clientId],
        limit: 1,
      )).single;
      expect(result.restored, 1);
      expect(saved['phone'], '999');
    },
  );

  test(
    'Directorio telefonico cuenta conflictos y no sobrescribe automaticamente',
    () async {
      final db = await DatabaseHelper.instance.database;
      await db.insert('clients', {
        'business_name': 'Negocio',
        'client_name': 'Cliente',
        'last_name_p': 'P',
        'last_name_m': '',
        'street': 'Calle',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '1',
        'phone': '111',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-CONFLICT',
        'external_branch_id': '1',
        'lat': 19.0,
        'lng': -99.0,
        'observations': '',
      });
      await db.insert('phone_directory', {
        'external_id': 'ERP-CONFLICT',
        'external_branch_id': '1',
        'business_name': 'Negocio',
        'client_name': 'Cliente P',
        'phone': '222',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      final updateResult = await PhoneDirectoryService()
          .createOrUpdateDirectory();
      final importResult = await PhoneDirectoryService()
          .importDirectoryToClients();

      final directory = (await db.query(
        'phone_directory',
        where: 'external_id = ? AND external_branch_id = ?',
        whereArgs: ['ERP-CONFLICT', '1'],
        limit: 1,
      )).single;
      final client = (await db.query(
        'clients',
        where: 'external_id = ? AND external_branch_id = ?',
        whereArgs: ['ERP-CONFLICT', '1'],
        limit: 1,
      )).single;

      expect(updateResult.conflicts, 1);
      expect(importResult.conflicts, 1);
      expect(directory['phone'], '222');
      expect(client['phone'], '111');
    },
  );

  test(
    'getSessions incluye sesiones legacy con route y frequency nulos cuando hay contexto activo',
    () async {
      final sessionDao = SessionDao();
      await sessionDao.insertSession(
        '2024-01-01T00:00:00.000',
        name: 'legacy-open',
        route: null,
        frequency: null,
      );
      await sessionDao.insertSession(
        '2024-01-02T00:00:00.000',
        name: 'matched-open',
        route: 7,
        frequency: 3,
      );

      final sessions = await sessionDao.getSessions(route: 7, frequency: 3);

      expect(sessions.length, 2);
      expect(sessions.map((row) => row['name']).toSet(), {
        'legacy-open',
        'matched-open',
      });
    },
  );

  test(
    'getGuideSessions lista recorridos guia y excluye sesiones tracking',
    () async {
      final sessionDao = SessionDao();
      await sessionDao.insertSession(
        DateTime.now().toIso8601String(),
        name: 'Importado guia.kml',
        route: 4,
        frequency: 2,
        kind: SessionDao.kindGuide,
      );
      await sessionDao.insertSession(
        DateTime.now().toIso8601String(),
        name: 'Ruta automática',
        route: 4,
        frequency: 2,
        kind: SessionDao.kindTracking,
      );

      final guides = await sessionDao.getGuideSessions(route: 4, frequency: 2);

      expect(guides.length, 1);
      expect(guides.single['name'], 'Importado guia.kml');
      expect(guides.single['kind'], SessionDao.kindGuide);
    },
  );

  test(
    'Seguimiento no reutiliza visitas de una sesion tracking activa de otro dia',
    () async {
      final db = await DatabaseHelper.instance.database;
      final clientId = await _insertFollowClient(
        route: 4,
        frequency: 2,
        externalId: 'ERP-FOLLOW-OLD',
      );

      final sessionDao = SessionDao();
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final oldSessionId = await sessionDao.insertSession(
        yesterday.toIso8601String(),
        name: 'sesion vieja abierta',
        route: 4,
        frequency: 2,
        kind: SessionDao.kindTracking,
      );
      await sessionDao.registerVisit(
        oldSessionId,
        clientId,
        yesterday.toIso8601String(),
      );

      final controller = MapScreenController(mapController: MapController());
      await controller.initialize(followMode: true, frequency: 2, route: 4);

      expect(controller.logic.currentSessionId, isNot(oldSessionId));
      expect(controller.visitedSession, isEmpty);

      final oldSession = (await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [oldSessionId],
        limit: 1,
      )).single;
      expect(oldSession['end_time'], isNotNull);

      final newSession = (await db.query(
        'sessions',
        where: 'id = ?',
        whereArgs: [controller.logic.currentSessionId],
        limit: 1,
      )).single;
      expect(newSession['kind'], SessionDao.kindTracking);

      controller.dispose();
    },
  );

  test(
    'Seguimiento reutiliza una sesion tracking activa del dia actual',
    () async {
      await _insertFollowClient(
        route: 5,
        frequency: 3,
        externalId: 'ERP-FOLLOW-TODAY',
      );

      final sessionDao = SessionDao();
      final todaySessionId = await sessionDao.insertSession(
        DateTime.now().toIso8601String(),
        name: 'sesion de hoy',
        route: 5,
        frequency: 3,
        kind: SessionDao.kindTracking,
      );

      final controller = MapScreenController(mapController: MapController());
      await controller.initialize(followMode: true, frequency: 3, route: 5);

      expect(controller.logic.currentSessionId, todaySessionId);

      final sessions = await sessionDao.getTrackingSessions(
        route: 5,
        frequency: 3,
      );
      expect(sessions.length, 1);

      controller.dispose();
    },
  );

  test(
    'Una sesion tracking no contamina visitedSession del dia siguiente',
    () async {
      final clientId = await _insertFollowClient(
        route: 6,
        frequency: 4,
        externalId: 'ERP-FOLLOW-NEXT-DAY',
      );

      final sessionDao = SessionDao();
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      final oldSessionId = await sessionDao.insertSession(
        yesterday.toIso8601String(),
        name: 'tracking ayer',
        route: 6,
        frequency: 4,
        kind: SessionDao.kindTracking,
      );
      await sessionDao.registerVisit(
        oldSessionId,
        clientId,
        yesterday.toIso8601String(),
      );

      final controller = MapScreenController(mapController: MapController());
      await controller.initialize(followMode: true, frequency: 4, route: 6);

      expect(controller.logic.currentSessionId, isNot(oldSessionId));
      expect(controller.visitedSession, isNot(contains(clientId)));

      controller.dispose();
    },
  );

  test('Android Auto filtra por tracking activo del dia actual', () async {
    final source = await File(
      'android/app/src/main/kotlin/com/example/tracker_osm/auto/AtlasReadOnlyDatabase.kt',
    ).readAsString();

    expect(source, contains("kind = 'tracking'"));
    expect(source, contains('substr(start_time, 1, 10) = ?'));
    expect(source, contains('todayIsoDate()'));
  });

  testWidgets(
    'SelectOperationScreen muestra estado vacío con accesos de importación y respaldo',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SelectOperationScreen(licenseService: FakeLicenseService()),
        ),
      );

      await tester.pump();

      final screenState =
          tester.state(find.byType(SelectOperationScreen)) as dynamic;
      screenState.setState(() {
        screenState.loading = false;
        screenState.operations = <Map<String, dynamic>>[];
      });
      await tester.pump();

      expect(find.text('No hay operaciones disponibles'), findsOneWidget);
      expect(find.text('Importar datos'), findsOneWidget);
      expect(find.text('Restaurar respaldo'), findsOneWidget);
    },
  );

  test(
    'MapScreenController propaga cambios de logic a la UI cuando se recargan clientes',
    () async {
      final db = await DatabaseHelper.instance.database;
      await db.insert('clients', {
        'business_name': 'Negocio original',
        'client_name': 'Cliente original',
        'last_name_p': 'P',
        'last_name_m': 'M',
        'street': 'Calle original',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '1',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-LOGIC',
        'lat': 19.0,
        'lng': -99.0,
        'observations': 'obs original',
      });

      final controller = MapScreenController(mapController: MapController());
      controller.logic.activeRoute = 1;
      controller.logic.activeFrequency = 2;
      controller.viewState.availableRoutes = [1];

      var notifications = 0;
      controller.addListener(() {
        notifications++;
      });

      await controller.logic.loadClients();

      expect(notifications, 1);
      expect(controller.clients.length, 1);

      controller.dispose();
    },
  );

  testWidgets(
    'ClientMarkerLayer actualiza la posición del marcador al cambiar clientes',
    (WidgetTester tester) async {
      final initialClients = [
        {
          'id': 1,
          'lat': 19.0,
          'lng': -99.0,
          'frequency': 2,
          'has_fridge': 0,
          'has_display': 0,
          'has_cooler': 0,
          'has_tables': 0,
        },
      ];

      final updatedClients = [
        {
          'id': 1,
          'lat': 19.2,
          'lng': -99.2,
          'frequency': 2,
          'has_fridge': 0,
          'has_display': 0,
          'has_cooler': 0,
          'has_tables': 0,
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: FlutterMap(
            mapController: MapController(),
            options: MapOptions(
              initialCenter: const LatLng(19.0, -99.0),
              initialZoom: 10,
            ),
            children: [
              ClientMarkerLayer(
                clients: initialClients,
                followMode: false,
                visitedToday: const [],
                visitedSession: const [],
                selectedClientId: 1,
                getColor: (_) => Colors.green,
                onTap: (_) {},
              ),
            ],
          ),
        ),
      );

      final initialMarkerLayer = tester.widget<MarkerLayer>(
        find.byType(MarkerLayer),
      );
      expect(initialMarkerLayer.markers.first.point.latitude, 19.0);
      expect(initialMarkerLayer.markers.first.point.longitude, -99.0);

      await tester.pumpWidget(
        MaterialApp(
          home: FlutterMap(
            mapController: MapController(),
            options: MapOptions(
              initialCenter: const LatLng(19.0, -99.0),
              initialZoom: 10,
            ),
            children: [
              ClientMarkerLayer(
                clients: updatedClients,
                followMode: false,
                visitedToday: const [],
                visitedSession: const [],
                selectedClientId: 1,
                getColor: (_) => Colors.green,
                onTap: (_) {},
              ),
            ],
          ),
        ),
      );

      final updatedMarkerLayer = tester.widget<MarkerLayer>(
        find.byType(MarkerLayer),
      );
      expect(updatedMarkerLayer.markers.first.point.latitude, 19.2);
      expect(updatedMarkerLayer.markers.first.point.longitude, -99.2);
    },
  );

  testWidgets(
    'ClientMarkerLayer actualiza la posicion aunque cambie el mismo objeto cliente',
    (WidgetTester tester) async {
      final clients = [
        {
          'id': 1,
          'lat': 19.0,
          'lng': -99.0,
          'frequency': 2,
          'has_fridge': 0,
          'has_display': 0,
          'has_cooler': 0,
          'has_tables': 0,
        },
      ];

      Future<void> pumpLayer() {
        return tester.pumpWidget(
          MaterialApp(
            home: FlutterMap(
              mapController: MapController(),
              options: MapOptions(
                initialCenter: const LatLng(19.0, -99.0),
                initialZoom: 10,
              ),
              children: [
                ClientMarkerLayer(
                  clients: clients,
                  followMode: false,
                  visitedToday: const [],
                  visitedSession: const [],
                  selectedClientId: 1,
                  getColor: (_) => Colors.green,
                  onTap: (_) {},
                ),
              ],
            ),
          ),
        );
      }

      await pumpLayer();

      final initialMarkerLayer = tester.widget<MarkerLayer>(
        find.byType(MarkerLayer),
      );
      expect(initialMarkerLayer.markers.first.point.latitude, 19.0);
      expect(initialMarkerLayer.markers.first.point.longitude, -99.0);

      clients.first['lat'] = 19.2;
      clients.first['lng'] = -99.2;
      await pumpLayer();

      final updatedMarkerLayer = tester.widget<MarkerLayer>(
        find.byType(MarkerLayer),
      );
      expect(updatedMarkerLayer.markers.first.point.latitude, 19.2);
      expect(updatedMarkerLayer.markers.first.point.longitude, -99.2);
    },
  );

  testWidgets(
    'MapScreenController refresca el marcador después de mover cliente en seguimiento',
    (WidgetTester tester) async {
      final db = await DatabaseHelper.instance.database;
      final clientId = await db.insert('clients', {
        'business_name': 'Negocio original',
        'client_name': 'Cliente original',
        'last_name_p': 'P',
        'last_name_m': 'M',
        'street': 'Calle original',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '1',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-MOVE',
        'lat': 19.0,
        'lng': -99.0,
        'observations': 'obs original',
      });

      final mapController = MapController();
      final controller = MapScreenController(mapController: mapController);
      controller.logic.activeRoute = 1;
      controller.logic.activeFrequency = 2;

      await tester.pumpWidget(
        MaterialApp(
          home: FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: const LatLng(10.0, 10.0),
              initialZoom: 15,
            ),
            children: const [],
          ),
        ),
      );
      await tester.pump();
      await controller.logic.loadClients();

      expect(controller.clients.first['lat'], 19.0);
      expect(controller.clients.first['lng'], -99.0);

      final moved = await controller.moveClient(
        clientId,
        const LatLng(19.2, -99.2),
      );

      expect(moved, isTrue);
      expect(controller.selectedClient?['id'], clientId);
      expect(controller.clients.first['lat'], 19.2);
      expect(controller.clients.first['lng'], -99.2);
      await tester.pump();
      expect(
        controller.mapController.camera.center.latitude,
        closeTo(19.2, 1e-9),
      );
      expect(
        controller.mapController.camera.center.longitude,
        closeTo(-99.2, 1e-9),
      );

      controller.dispose();
    },
  );

  test(
    'EditClientController guarda un cliente existente sin devolver falso',
    () async {
      final db = await DatabaseHelper.instance.database;
      final clientId = await db.insert('clients', {
        'business_name': 'Negocio original',
        'client_name': 'Cliente original',
        'last_name_p': 'P',
        'last_name_m': 'M',
        'street': 'Calle original',
        'street1': '',
        'street2': '',
        'postal_code': '00000',
        'number': '1',
        'colonia': 'Centro',
        'route': 1,
        'frequency': 2,
        'has_fridge': 0,
        'has_display': 0,
        'has_cooler': 0,
        'has_tables': 0,
        'route_order': 1,
        'external_id': 'ERP-EDITOR',
        'lat': 19.0,
        'lng': -99.0,
        'observations': 'obs original',
      });

      final controller = EditClientController();
      final data = await controller.loadClient(clientId);
      expect(data, isNotNull);

      final success = await controller.saveClient(
        clientId: clientId,
        businessName: 'Negocio actualizado',
        clientName: 'Cliente actualizado',
        lastNameP: 'P',
        lastNameM: 'M',
        street: 'Calle actualizada',
        street1: '',
        street2: '',
        postalCode: '00001',
        number: '2',
        phone: '',
        colony: 'Centro',
        externalId: 'ERP-EDITOR-2',
        observations: 'obs actualizadas',
      );

      expect(success, isTrue);

      final saved = await db.query(
        'clients',
        where: 'id = ?',
        whereArgs: [clientId],
        limit: 1,
      );

      expect(saved.single['business_name'], 'Negocio actualizado');
      expect(saved.single['observations'], 'obs actualizadas');
    },
  );
}
