import 'dart:convert';
import 'dart:math';

import '../models/payment.dart';
import '../models/redeem_token.dart';
import '../models/subscription.dart';

/// Subscription plans, the user's subscription and the QR codes used to
/// redeem cups. This one works in memory with sample data (tests,
/// `--dart-define=SAMPLE_DATA=true`); [SupabaseSubscriptionRepository] is the
/// real one.
class SubscriptionRepository {
  SubscriptionRepository({this._activeSubscription});

  static const _tokenLifetime = Duration(minutes: 1);

  Subscription? _activeSubscription;
  final _payments = <Payment>[];

  Future<List<SubscriptionPlan>> fetchPlans() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return _plans;
  }

  Future<Subscription?> fetchActiveSubscription() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return _activeSubscription;
  }

  /// Newest first.
  Future<List<Payment>> fetchPayments() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return List.unmodifiable(_payments);
  }

  /// Nothing is charged yet. Real payments go through a payment provider:
  /// coffee is a physical good, so Apple's in-app purchase doesn't apply.
  Future<Subscription> purchase(SubscriptionPlan plan) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final now = DateTime.now();
    _payments.insert(
      0,
      Payment(planTitle: plan.title, amountTenge: plan.priceTenge, paidAt: now),
    );
    return _activeSubscription = Subscription(
      id: 'sub_${now.microsecondsSinceEpoch}',
      plan: plan,
      expiresAt: DateTime(now.year, now.month + 1, now.day),
    );
  }

  /// Sample codes are never scanned, so they are never redeemed.
  Future<bool> isRedeemed(RedeemToken token) async => false;

  /// The real backend must sign the token so the barista's app can verify it;
  /// a token generated on the device is only good for trying out the UI.
  Future<RedeemToken> issueRedeemToken(Subscription subscription) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final random = Random.secure();
    final nonce = base64Url.encode(
      List<int>.generate(12, (_) => random.nextInt(256)),
    );
    final now = DateTime.now();
    return RedeemToken(
      value: 'coffeepass:v1:${subscription.id}:$nonce',
      subscriptionId: subscription.id,
      issuedAt: now,
      expiresAt: now.add(_tokenLifetime),
    );
  }
}

const _plans = [
  SubscriptionPlan(
    id: 'lite',
    title: 'Лайт',
    cupsPerMonth: 8,
    priceTenge: 9900,
  ),
  SubscriptionPlan(
    id: 'daily',
    title: 'Каждый день',
    cupsPerMonth: 30,
    priceTenge: 24900,
  ),
  SubscriptionPlan(
    id: 'double',
    title: 'Двойной',
    cupsPerMonth: 60,
    priceTenge: 42900,
  ),
];
