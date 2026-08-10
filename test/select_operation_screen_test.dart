import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_osm/screens/select_operation_screen.dart';

void main() {
  test('extractDistinctRoutes devuelve solo rutas únicas ordenadas', () {
    final result = extractDistinctRoutes([
      {'route': 12},
      {'route': 12},
      {'route': 3},
      {'route': 9},
      {'route': 12},
      {'route': 0},
    ]);

    expect(result, [3, 9, 12]);
  });

  test('extractDistinctFrequencies devuelve solo frecuencias únicas ordenadas', () {
    final result = extractDistinctFrequencies([
      {'frequency': 3},
      {'frequency': 2},
      {'frequency': 3},
      {'frequency': 4},
      {'frequency': 1},
      {'frequency': 0},
    ]);

    expect(result, [1, 2, 3, 4]);
  });
}
