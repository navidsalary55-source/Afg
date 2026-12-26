import 'package:geolocator/geolocator.dart';
import 'i18n.dart' show tr, trf;
import 'models.dart';

/// موقعیت فعلی کاربر؛ اگر GPS خاموش یا اجازه داده نشود null برمی‌گرداند.
Future<LatLng?> getMyLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return null;
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return LatLng(p.latitude, p.longitude);
  } catch (_) {
    return null;
  }
}

double? distanceKm(LatLng? me, Ad ad) {
  if (me == null) return null;
  final p = ad.approxPos;
  return Geolocator.distanceBetween(me.lat, me.lng, p.lat, p.lng) / 1000;
}

String kmText(double km) =>
    km < 1 ? tr('کمتر از ۱ کیلومتر') : trf('حدود {0} کیلومتر', [fa(km.round())]);
