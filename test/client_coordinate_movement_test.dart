import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_osm/controllers/map_controller.dart';
import 'package:tracker_osm/controllers/map_screen_interactor.dart';
import 'package:tracker_osm/db/database_helper.dart';
import 'package:tracker_osm/services/client_service.dart';
import 'package:tracker_osm/services/client_coordinate_update_service.dart';

class _CoordinateServiceForMovement extends ClientCoordinateUpdateService {
  String? routeCode;
  String? clientCode;
  String? addressCode;

  @override
  Future<String> updateFroidCoordinatesForRoute({
    required String routeCode,
    required String clientCode,
    required String addressCode,
    required double latitude,
    required double longitude,
  }) async {
    this.routeCode = routeCode;
    this.clientCode = clientCode;
    this.addressCode = addressCode;
    return 'sqlite-test.db';
  }
}

MapScreenInteractor _interactor([
  _CoordinateServiceForMovement? coordinateService,
]) => MapScreenInteractor(
  MapControllerLogic(),
  coordinateUpdateService: coordinateService ?? _CoordinateServiceForMovement(),
);

Future<int> _insertClient({
  required String clientCode,
  required String addressCode,
  required double latitude,
  required double longitude,
}) async {
  final db = await DatabaseHelper.instance.database;
  return db.insert('clients', {
    'business_name': 'Negocio $clientCode-$addressCode',
    'client_name': 'Cliente',
    'last_name_p': 'Apellido',
    'last_name_m': '',
    'street': 'Calle anterior',
    'street1': '',
    'street2': '',
    'postal_code': '00000',
    'number': '1',
    'colonia': 'Centro',
    'route': 4,
    'frequency': 2,
    'has_fridge': 0,
    'has_display': 0,
    'has_cooler': 0,
    'has_tables': 0,
    'route_order': 1,
    'external_id': clientCode,
    'external_branch_id': addressCode,
    'lat': latitude,
    'lng': longitude,
  });
}

Map<String, dynamic> _froidRow({
  required String clientCode,
  required String addressCode,
  required double latitude,
  required double longitude,
  required String businessName,
}) => {
  'external_id': clientCode,
  'external_branch_id': addressCode,
  'business_name': businessName,
  'client_name': 'Cliente actualizado',
  'last_name_p': 'Apellido',
  'last_name_m': '',
  'street': 'Calle actualizada',
  'street1': 'Entre 1',
  'street2': 'Entre 2',
  'postal_code': '11111',
  'number': '20',
  'phone': '5551234',
  'colonia': 'Colonia nueva',
  'route': 4,
  'frequency': 2,
  'route_order': 3,
  'lat': latitude,
  'lng': longitude,
  'source_type': 'froid_client_import',
};

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.instance.database;
  });

  setUp(() async {
    final db = await DatabaseHelper.instance.database;
    await db.delete('pending_client_coordinates');
    await db.delete('change_log');
    await db.delete('clients');
  });

  test(
    'el movimiento original crea pendiente con identidad del domicilio',
    () async {
      final db = await DatabaseHelper.instance.database;
      final id = await _insertClient(
        clientCode: 'CLI-1',
        addressCode: 'ADDR-1',
        latitude: 19,
        longitude: -99,
      );

      final coordinateService = _CoordinateServiceForMovement();
      await _interactor(
        coordinateService,
      ).moveClient(id, const LatLng(19.4, -99.2));

      expect(coordinateService.routeCode, '4');
      expect(coordinateService.clientCode, 'CLI-1');
      expect(coordinateService.addressCode, 'ADDR-1');

      final pending = (await db.query('pending_client_coordinates')).single;
      expect(pending['client_id'], id);
      expect(pending['external_id'], 'CLI-1');
      expect(pending['external_branch_id'], 'ADDR-1');
      expect(pending['latitude'], 19.4);
      expect(pending['longitude'], -99.2);
      expect(pending['status'], 'pending');
    },
  );

  test(
    'FROID antiguo no revierte el pendiente y sí actualiza otros campos',
    () async {
      final db = await DatabaseHelper.instance.database;
      final id = await _insertClient(
        clientCode: 'CLI-2',
        addressCode: 'ADDR-2',
        latitude: 19,
        longitude: -99,
      );
      await _interactor().moveClient(id, const LatLng(19.5, -99.5));

      await ClientService().importClients([
        _froidRow(
          clientCode: 'CLI-2',
          addressCode: 'ADDR-2',
          latitude: 18,
          longitude: -98,
          businessName: 'Nombre actualizado desde FROID',
        ),
      ]);

      final client = (await db.query(
        'clients',
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      expect(client['lat'], 19.5);
      expect(client['lng'], -99.5);
      expect(client['business_name'], 'Nombre actualizado desde FROID');
      expect(client['street'], 'Calle actualizada');
      expect(client['phone'], '5551234');
    },
  );

  test('otro movimiento actualiza el mismo pendiente sin duplicarlo', () async {
    final db = await DatabaseHelper.instance.database;
    final id = await _insertClient(
      clientCode: 'CLI-3',
      addressCode: 'ADDR-3',
      latitude: 19,
      longitude: -99,
    );
    final interactor = _interactor();
    await interactor.moveClient(id, const LatLng(19.2, -99.2));
    await interactor.moveClient(id, const LatLng(19.6, -99.6));

    final rows = await db.query('pending_client_coordinates');
    expect(rows, hasLength(1));
    expect(rows.single['latitude'], 19.6);
    expect(rows.single['longitude'], -99.6);
    expect(rows.single['status'], 'pending');
  });

  test('pendiente de un domicilio no se aplica a otro domicilio', () async {
    final db = await DatabaseHelper.instance.database;
    final movedId = await _insertClient(
      clientCode: 'CLI-4',
      addressCode: 'ADDR-A',
      latitude: 19,
      longitude: -99,
    );
    final otherId = await _insertClient(
      clientCode: 'CLI-4',
      addressCode: 'ADDR-B',
      latitude: 20,
      longitude: -100,
    );
    await _interactor().moveClient(movedId, const LatLng(19.7, -99.7));

    await ClientService().importClients([
      _froidRow(
        clientCode: 'CLI-4',
        addressCode: 'ADDR-A',
        latitude: 18,
        longitude: -98,
        businessName: 'Domicilio A',
      ),
      _froidRow(
        clientCode: 'CLI-4',
        addressCode: 'ADDR-B',
        latitude: 21,
        longitude: -101,
        businessName: 'Domicilio B',
      ),
    ]);

    final moved = (await db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [movedId],
    )).single;
    final other = (await db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [otherId],
    )).single;
    expect(moved['lat'], 19.7);
    expect(moved['lng'], -99.7);
    expect(other['lat'], 21);
    expect(other['lng'], -101);
  });
}
