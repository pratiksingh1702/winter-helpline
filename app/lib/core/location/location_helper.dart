import 'package:geolocator/geolocator.dart';

class LocationResult {
  final double? lat;
  final double? lon;
  final String? error;

  const LocationResult({this.lat, this.lon, this.error});

  bool get hasLocation => lat != null && lon != null;
}

class LocationHelper {
  static Future<LocationResult> getCurrentLocation() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        return const LocationResult(error: 'Please turn on device GPS / Location services.');
      }

      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        return const LocationResult(error: 'Location permission was denied.');
      }
      if (perm == LocationPermission.deniedForever) {
        return const LocationResult(
          error: 'Location permission is permanently denied. Enable it in App Settings.',
        );
      }

      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        return LocationResult(lat: pos.latitude, lon: pos.longitude);
      } catch (_) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          return LocationResult(lat: last.latitude, lon: last.longitude);
        }
        return const LocationResult(error: 'Could not lock GPS signal. Please type or drag on the map.');
      }
    } catch (e) {
      return LocationResult(error: 'GPS unavailable: $e');
    }
  }
}
