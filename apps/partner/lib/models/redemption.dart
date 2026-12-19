/// A cup given out to a subscriber.
class Redemption {
  const Redemption({
    required this.customerName,
    required this.planTitle,
    required this.cupsLeft,
    required this.cupsPerMonth,
    required this.redeemedAt,
  });

  final String customerName;
  final String planTitle;

  /// After this cup.
  final int cupsLeft;
  final int cupsPerMonth;
  final DateTime redeemedAt;
}

enum RejectionReason {
  notCoffeePass,
  alreadyUsed,
  noCupsLeft,

  /// The code is older than a minute: the customer's app shows a new one.
  expired,

  /// The customer's subscription ended or was cancelled.
  noSubscription,

  /// The customer already had today's cups (2 a day, at all shops together).
  dailyLimit,

  /// This shop is paused for subscribers (rush hour).
  shopPaused,
}

sealed class RedeemResult {
  const RedeemResult();
}

class RedeemAccepted extends RedeemResult {
  const RedeemAccepted(this.redemption);

  final Redemption redemption;
}

class RedeemRejected extends RedeemResult {
  const RedeemRejected(this.reason);

  final RejectionReason reason;
}
