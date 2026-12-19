import 'dart:math';

class SubscriptionPlan {
  const SubscriptionPlan({
    required this.id,
    required this.title,
    required this.cupsPerMonth,
    required this.priceTenge,
  });

  final String id;
  final String title;
  final int cupsPerMonth;

  /// Per month.
  final int priceTenge;

  int get pricePerCupTenge => (priceTenge / cupsPerMonth).round();
}

class Subscription {
  const Subscription({
    required this.id,
    required this.plan,
    required this.expiresAt,
    this.cupsUsed = 0,
  });

  final String id;
  final SubscriptionPlan plan;
  final DateTime expiresAt;
  final int cupsUsed;

  int get cupsLeft => max(0, plan.cupsPerMonth - cupsUsed);

  bool isActiveAt(DateTime time) => time.isBefore(expiresAt);
}
