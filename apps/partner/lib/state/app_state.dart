import 'package:material_ui/material_ui.dart';

import '../data/account_repository.dart';
import '../data/backend_error.dart';
import '../data/redemption_repository.dart';
import '../models/redeem_code.dart';
import '../models/redemption.dart';
import '../models/shop.dart';

class AppState extends ChangeNotifier {
  AppState({required this._repository, AccountRepository? account})
    : _account = account ?? AccountRepository();

  final RedemptionRepository _repository;
  final AccountRepository _account;

  late bool _isSignedIn = _account.isSignedIn;
  Shop? _shop;
  String? _shopError;
  List<Redemption> _todayRedemptions = const [];
  bool _isLoadingHistory = false;
  String? _historyError;

  bool get isSignedIn => _isSignedIn;

  /// The account in use, shown so the barista can tell.
  String get email => _account.email;

  /// Null while loading, or if it couldn't be loaded (see [shopError]).
  Shop? get shop => _shop;

  /// Why the shop couldn't be loaded, e.g. the account isn't on a shop's team.
  String? get shopError => _shopError;

  /// Newest first.
  List<Redemption> get todayRedemptions => _todayRedemptions;
  bool get isLoadingHistory => _isLoadingHistory;
  String? get historyError => _historyError;

  Future<void> start() async {
    if (!_isSignedIn) return;
    // The shop first: the history is that shop's.
    await loadShop();
    if (_shop != null) await loadHistory();
  }

  Future<void> loadShop() async {
    _shopError = null;
    notifyListeners();
    try {
      _shop = await _repository.fetchShop();
    } catch (error) {
      _shopError = describeError(
        error,
        fallback:
            'Не удалось загрузить кофейню. Проверьте подключение к интернету.',
      );
    }
    notifyListeners();
  }

  /// Throws if signing in fails; [describeError] words the reason.
  Future<void> signIn({required String email, required String password}) async {
    await _account.signIn(email: email, password: password);
    _isSignedIn = true;
    notifyListeners();
    await start();
  }

  Future<void> signOut() async {
    await _account.signOut();
    forgetSignedOutUser();
  }

  /// The session ended (signed out, expired): back to the sign-in screen.
  void forgetSignedOutUser() {
    if (!_isSignedIn) return;
    _isSignedIn = false;
    _shop = null;
    _shopError = null;
    _todayRedemptions = const [];
    notifyListeners();
  }

  Future<void> loadHistory() async {
    _isLoadingHistory = true;
    _historyError = null;
    notifyListeners();
    try {
      _todayRedemptions = await _repository.fetchTodayRedemptions();
    } catch (_) {
      _historyError =
          'Не удалось загрузить историю. Проверьте подключение к интернету.';
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  /// Throws if the code couldn't be checked, e.g. without internet.
  Future<RedeemResult> redeem(String scannedText) async {
    final code = RedeemCode.tryParse(scannedText);
    if (code == null) {
      return const RedeemRejected(RejectionReason.notCoffeePass);
    }
    final result = await _repository.redeem(code);
    if (result case RedeemAccepted(:final redemption)) {
      _todayRedemptions = [redemption, ..._todayRedemptions];
      notifyListeners();
    }
    return result;
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// Rebuilds [context] whenever the state changes.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Doesn't rebuild [context]; for callbacks.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
