import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';

import '../data/coffee_shop_repository.dart';
import '../data/subscription_repository.dart';
import '../models/coffee_shop.dart';
import '../models/redeem_token.dart';
import '../models/subscription.dart';
import '../services/location_service.dart';

/// App-wide state: partner coffee shops, the user's location and their
/// subscription.
class AppState extends ChangeNotifier {
  AppState({
    required this._shopRepository,
    required this._subscriptionRepository,
    required this._locationService,
  });

  final CoffeeShopRepository _shopRepository;
  final SubscriptionRepository _subscriptionRepository;
  final LocationService _locationService;

  List<CoffeeShop> _shops = const [];
  bool _isLoadingShops = false;
  String? _shopsError;
  LatLng? _userLocation;

  Subscription? _subscription;
  bool _isLoadingSubscription = false;
  String? _subscriptionError;

  List<CoffeeShop> get shops => _shops;
  bool get isLoadingShops => _isLoadingShops;
  String? get shopsError => _shopsError;

  /// Null until the location is known, or if it is unavailable.
  LatLng? get userLocation => _userLocation;

  bool get isLoadingSubscription => _isLoadingSubscription;
  String? get subscriptionError => _subscriptionError;

  /// Null if the user has no subscription or it has expired.
  Subscription? get activeSubscription {
    final subscription = _subscription;
    return subscription != null && subscription.isActiveAt(DateTime.now())
        ? subscription
        : null;
  }

  /// Nearest first; in the original order while the location is unknown.
  List<CoffeeShop> get shopsByDistance {
    if (_userLocation == null) return _shops;
    return [..._shops]
      ..sort((a, b) => distanceTo(a)!.compareTo(distanceTo(b)!));
  }

  /// In meters; null while the user's location is unknown.
  double? distanceTo(CoffeeShop shop) {
    final userLocation = _userLocation;
    if (userLocation == null) return null;
    return const Distance().as(LengthUnit.Meter, userLocation, shop.location);
  }

  Future<void> loadShops() async {
    _isLoadingShops = true;
    _shopsError = null;
    notifyListeners();
    final locating = refreshLocation();
    try {
      _shops = await _shopRepository.fetchShops();
      // Show the shops before the location, which may wait on the
      // permission prompt.
      notifyListeners();
      await locating;
    } catch (_) {
      _shopsError =
          'Не удалось загрузить кофейни. Проверьте подключение к интернету.';
    } finally {
      _isLoadingShops = false;
      notifyListeners();
    }
  }

  Future<void> refreshLocation() async {
    _userLocation = await _locationService.currentLocation();
    notifyListeners();
  }

  Future<void> loadSubscription() async {
    _isLoadingSubscription = true;
    _subscriptionError = null;
    notifyListeners();
    try {
      _subscription = await _subscriptionRepository.fetchActiveSubscription();
    } catch (_) {
      _subscriptionError =
          'Не удалось загрузить подписку. Проверьте подключение к интернету.';
    } finally {
      _isLoadingSubscription = false;
      notifyListeners();
    }
  }

  Future<List<SubscriptionPlan>> fetchPlans() =>
      _subscriptionRepository.fetchPlans();

  Future<void> subscribe(SubscriptionPlan plan) async {
    _subscription = await _subscriptionRepository.purchase(plan);
    notifyListeners();
  }

  Future<RedeemToken> issueRedeemToken() {
    final subscription = activeSubscription;
    if (subscription == null) throw StateError('No active subscription');
    return _subscriptionRepository.issueRedeemToken(subscription);
  }
}

/// Provides [AppState] to the widget tree.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// Returns the state and rebuilds [context] whenever it changes.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Returns the state without rebuilding on changes; for callbacks.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
