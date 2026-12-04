// Web implementation of the location service using Geolocator's browser
// backend. Browser permission and secure-context errors are propagated.

import 'package:dating/platform/location/app_position.dart';
import 'package:geolocator/geolocator.dart';

class LocationServiceWeb {
  /// Requests the current position through the browser's Geolocation API.
  Future<AppPosition> getCurrentPosition() async {
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
    return AppPosition(
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      accuracy: position.accuracy,
      speed: position.speed,
    );
  }

  /// Returns true when geolocation is available in the current context.
  /// Always returns true because this file is only selected on web targets.
  bool get isSupported => true;
}
