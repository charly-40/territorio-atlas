import 'package:flutter/material.dart';

class MapRouteSelector extends StatelessWidget {
  final List<int> routes;
  final int? selectedRoute;
  final ValueChanged<int> onRouteChanged;

  const MapRouteSelector({
    super.key,
    required this.routes,
    required this.selectedRoute,
    required this.onRouteChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 80,
      left: 10,
      right: 10,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(color: Colors.black26, blurRadius: 4),
          ],
        ),
        child: DropdownButton<int>(
          value: selectedRoute,
          isExpanded: true,
          underline: const SizedBox(),
          items: routes.map((route) {
            return DropdownMenuItem(value: route, child: Text('Ruta $route'));
          }).toList(),
          onChanged: (value) {
            if (value != null) onRouteChanged(value);
          },
        ),
      ),
    );
  }
}
