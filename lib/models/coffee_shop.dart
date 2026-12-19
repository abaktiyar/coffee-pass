import 'package:latlong2/latlong.dart';

class CoffeeShop {
  const CoffeeShop({
    required this.id,
    required this.name,
    required this.address,
    required this.location,
    required this.rating,
    required this.opensAtHour,
    required this.closesAtHour,
    required this.description,
    required this.includedDrinks,
  });

  final String id;
  final String name;
  final String address;
  final LatLng location;
  final double rating;

  /// 0–24; a shop open until midnight has [closesAtHour] = 24.
  final int opensAtHour;
  final int closesAtHour;

  final String description;

  /// Drinks available with a subscription.
  final List<String> includedDrinks;

  bool isOpenAt(DateTime time) {
    final hour = time.hour;
    if (opensAtHour < closesAtHour) {
      return opensAtHour <= hour && hour < closesAtHour;
    }
    return hour >= opensAtHour || hour < closesAtHour; // overnight, e.g. 18–02
  }

  String get opensAtLabel => '${_twoDigits(opensAtHour)}:00';
  String get closesAtLabel => '${_twoDigits(closesAtHour % 24)}:00';

  static String _twoDigits(int hour) => hour.toString().padLeft(2, '0');
}
