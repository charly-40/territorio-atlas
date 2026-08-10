// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_osm/license/license_repository.dart';
import 'package:tracker_osm/license/license_service.dart';
import 'package:tracker_osm/license/license_screen.dart';
import 'package:tracker_osm/screens/dashboard_screen.dart';
import 'package:tracker_osm/services/operation_context_service.dart';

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

void main() {
  testWidgets('License screen loads without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LicenseScreen(
          licenseService: FakeLicenseService(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Modo prueba'), findsOneWidget);
    expect(find.text('Token de licencia'), findsOneWidget);
    expect(find.text('Activar'), findsOneWidget);
  });

  testWidgets('Dashboard uses operational header and removes the legacy hero', (
    WidgetTester tester,
  ) async {
    OperationContextService.clear();

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          licenseService: FakeLicenseService(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Centro de control territorial'), findsOneWidget);
    expect(find.text('Operación activa'), findsOneWidget);
    expect(find.text('Seguimiento'), findsWidgets);
    expect(find.text('Sincronización ERP'), findsOneWidget);
    expect(find.text('Bienvenido de nuevo'), findsNothing);
  });
}
