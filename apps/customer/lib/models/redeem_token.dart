/// A short-lived, one-time code the user shows at the counter to get a cup.
class RedeemToken {
  const RedeemToken({
    required this.value,
    required this.subscriptionId,
    required this.issuedAt,
    required this.expiresAt,
  });

  /// The string encoded in the QR code.
  final String value;
  final String subscriptionId;
  final DateTime issuedAt;
  final DateTime expiresAt;

  bool isValidAt(DateTime time) => time.isBefore(expiresAt);
}
