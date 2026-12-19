import '../models/redeem_code.dart';
import '../models/redemption.dart';
import '../models/shop.dart';

/// Works in memory with sample customers (tests,
/// `--dart-define=SAMPLE_DATA=true`); [SupabaseRedemptionRepository] is the
/// real one.
class RedemptionRepository {
  RedemptionRepository({
    this._networkDelay = const Duration(milliseconds: 400),
  });

  static const _shop = Shop(name: 'Зерно', address: 'пр. Абая, 44');

  final Duration _networkDelay;
  final _usedNonces = <String>{};
  final _cupsUsedBySubscription = <String, int>{};

  /// Newest first, starting with a few sample cups from earlier today.
  late final _redemptions = [
    for (final (index, minutesAgo) in const [9, 34, 72, 160].indexed)
      _sampleCustomers[index + 1].redemption(
        cupsUsed: _sampleCustomers[index + 1].cupsUsedBefore,
        redeemedAt: DateTime.now().subtract(Duration(minutes: minutesAgo)),
      ),
  ];

  Future<Shop> fetchShop() async {
    await Future<void>.delayed(_networkDelay);
    return _shop;
  }

  /// Newest first.
  Future<List<Redemption>> fetchTodayRedemptions() async {
    await Future<void>.delayed(_networkDelay);
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    return _redemptions
        .where((redemption) => !redemption.redeemedAt.isBefore(startOfDay))
        .toList(growable: false);
  }

  /// The real backend must also check the code's signature and expiry, which
  /// the customer app's sample codes don't carry.
  Future<RedeemResult> redeem(RedeemCode code) async {
    await Future<void>.delayed(_networkDelay);
    if (_usedNonces.contains(code.nonce)) {
      return const RedeemRejected(RejectionReason.alreadyUsed);
    }

    // The same subscription always maps to the same sample customer.
    final codeUnitSum = code.subscriptionId.codeUnits.fold(0, (a, b) => a + b);
    final customer = _sampleCustomers[codeUnitSum % _sampleCustomers.length];
    final cupsUsed =
        _cupsUsedBySubscription[code.subscriptionId] ?? customer.cupsUsedBefore;
    if (cupsUsed >= customer.cupsPerMonth) {
      return const RedeemRejected(RejectionReason.noCupsLeft);
    }

    _usedNonces.add(code.nonce);
    _cupsUsedBySubscription[code.subscriptionId] = cupsUsed + 1;
    final redemption = customer.redemption(
      cupsUsed: cupsUsed + 1,
      redeemedAt: DateTime.now(),
    );
    _redemptions.insert(0, redemption);
    return RedeemAccepted(redemption);
  }
}

class _SampleCustomer {
  const _SampleCustomer(
    this.name,
    this.planTitle,
    this.cupsPerMonth,
    this.cupsUsedBefore,
  );

  final String name;
  final String planTitle;
  final int cupsPerMonth;
  final int cupsUsedBefore;

  Redemption redemption({
    required int cupsUsed,
    required DateTime redeemedAt,
  }) => Redemption(
    customerName: name,
    planTitle: planTitle,
    cupsLeft: cupsPerMonth - cupsUsed,
    cupsPerMonth: cupsPerMonth,
    redeemedAt: redeemedAt,
  );
}

/// Plans match the customer app's sample plans.
const _sampleCustomers = [
  _SampleCustomer('Алия', 'Каждый день', 30, 8),
  _SampleCustomer('Данияр', 'Лайт', 8, 5),
  _SampleCustomer('Мадина', 'Двойной', 60, 21),
  _SampleCustomer('Тимур', 'Каждый день', 30, 2),
  _SampleCustomer('Айгерим', 'Лайт', 8, 7),
];
