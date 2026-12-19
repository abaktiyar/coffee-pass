import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../data/account_repository.dart';
import '../data/coffee_shop_repository.dart';
import '../data/settings_repository.dart';
import '../data/subscription_repository.dart';
import '../models/coffee_shop.dart';
import '../models/payment.dart';
import '../models/redeem_token.dart';
import '../models/subscription.dart';
import '../models/user.dart';
import '../services/location_service.dart';

/// App-wide state: the signed-in user, partner coffee shops, the user's
/// location and their subscription.
class AppState extends ChangeNotifier {
  AppState({
    required this._accountRepository,
    required this._shopRepository,
    required this._subscriptionRepository,
    required this._settingsRepository,
    required this._locationService,
  });

  final AccountRepository _accountRepository;
  final CoffeeShopRepository _shopRepository;
  final SubscriptionRepository _subscriptionRepository;
  final SettingsRepository _settingsRepository;
  final LocationService _locationService;

  final _themeMode = ValueNotifier(ThemeMode.system);

  User? _user;
  bool _isLoadingAccount = true;

  List<CoffeeShop> _shops = const [];
  bool _isLoadingShops = false;
  String? _shopsError;
  LatLng? _userLocation;

  Subscription? _subscription;
  bool _isLoadingSubscription = false;
  String? _subscriptionError;

  /// Null when signed out.
  User? get user => _user;
  bool get isLoadingAccount => _isLoadingAccount;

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

  /// Separate from the other state so that changing it rebuilds only the
  /// app's theme.
  ValueListenable<ThemeMode> get themeMode => _themeMode;

  Future<void> start() async {
    final (user, themeMode) = await (
      _accountRepository.fetchCurrentUser(),
      _settingsRepository.fetchThemeMode(),
    ).wait;
    _user = user;
    _themeMode.value = themeMode;
    _isLoadingAccount = false;
    notifyListeners();
    if (_user != null) _loadUserData();
  }

  Future<void> setThemeMode(ThemeMode mode) {
    _themeMode.value = mode;
    return _settingsRepository.saveThemeMode(mode);
  }

  /// True when signing in asks for an email and a password (the real
  /// backend); false for the sample account, which signs in at once.
  bool get usesEmailSignIn => _accountRepository.usesEmailSignIn;

  /// Throws if signing in fails; [describeError] words the reason.
  Future<void> signIn({String email = '', String password = ''}) async {
    _user = await _accountRepository.signIn(email: email, password: password);
    notifyListeners();
    _loadUserData();
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    _user = await _accountRepository.signUp(
      name: name,
      email: email,
      password: password,
    );
    notifyListeners();
    _loadUserData();
  }

  Future<void> signOut() async {
    await _accountRepository.signOut();
    _forgetUser();
  }

  /// The session ended without the user asking (e.g. it expired or the
  /// account was removed): back to the intro.
  void forgetSignedOutUser() {
    if (_user != null) _forgetUser();
  }

  Future<void> deleteAccount() async {
    await _accountRepository.deleteAccount();
    _forgetUser();
  }

  void _loadUserData() {
    loadShops();
    loadSubscription();
  }

  void _forgetUser() {
    _user = null;
    _subscription = null;
    notifyListeners();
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

  Future<List<Payment>> fetchPayments() =>
      _subscriptionRepository.fetchPayments();

  Future<void> subscribe(SubscriptionPlan plan) async {
    _subscription = await _subscriptionRepository.purchase(plan);
    notifyListeners();
  }

  Future<RedeemToken> issueRedeemToken() {
    final subscription = activeSubscription;
    if (subscription == null) throw StateError('No active subscription');
    return _subscriptionRepository.issueRedeemToken(subscription);
  }

  /// Whether a barista has used [token]. Once one has, the cups are reloaded.
  Future<bool> checkRedeemed(RedeemToken token) async {
    final redeemed = await _subscriptionRepository.isRedeemed(token);
    if (redeemed) await loadSubscription();
    return redeemed;
  }

  @override
  void dispose() {
    _themeMode.dispose();
    super.dispose();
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
