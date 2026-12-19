import 'package:material_ui/material_ui.dart';

import '../data/redemption_repository.dart';
import '../models/redeem_code.dart';
import '../models/redemption.dart';
import '../models/shop.dart';

class AppState extends ChangeNotifier {
  AppState({required this._repository});

  final RedemptionRepository _repository;

  Shop? _shop;
  List<Redemption> _todayRedemptions = const [];
  bool _isLoadingHistory = false;
  String? _historyError;

  /// Null while loading.
  Shop? get shop => _shop;

  /// Newest first.
  List<Redemption> get todayRedemptions => _todayRedemptions;
  bool get isLoadingHistory => _isLoadingHistory;
  String? get historyError => _historyError;

  Future<void> start() async {
    loadHistory();
    _shop = await _repository.fetchShop();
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
