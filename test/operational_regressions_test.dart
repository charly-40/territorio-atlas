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
  await db.delete('change_log');
  await db.delete('sessions');
  await db.delete('clients');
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
