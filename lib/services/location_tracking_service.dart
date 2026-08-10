import 'package:latlong2/latlong.dart';

class LocationTrackingService {
  LatLng? _lastStablePosition;
  DateTime? _lastUpdateTime;

  LatLng? get lastStablePosition => _lastStablePosition;

  bool acceptsPosition(LatLng position) {
    if (_lastStablePosition == null) {
      _lastStablePosition = position;
      _lastUpdateTime = DateTime.now();
      return true;
    }

    final now = DateTime.now();
    final seconds = _lastUpdateTime == null
        ? 0.0
        : now.difference(_lastUpdateTime!).inMilliseconds / 1000;

    if (seconds > 0) {
      final distance = const Distance().as(
        LengthUnit.Meter,
        _lastStablePosition!,
        position,
      );
      final speed = (distance / seconds) * 3.6;

      if (speed > 150) return false;
    }

    _lastStablePosition = position;
    _lastUpdateTime = now;
    return true;
  }
}
