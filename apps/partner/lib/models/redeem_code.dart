/// A customer's QR code as the customer app encodes it:
/// `coffeepass:v1:<subscription id>:<nonce>`.
class RedeemCode {
  const RedeemCode({required this.subscriptionId, required this.nonce});

  static const _prefix = 'coffeepass';
  static const _version = 'v1';

  final String subscriptionId;

  /// Unique per code, so that each code is redeemed only once.
  final String nonce;

  /// The code's text, as the backend checks it.
  String get value => '$_prefix:$_version:$subscriptionId:$nonce';

  /// Null for anything that isn't a Coffee Pass code.
  static RedeemCode? tryParse(String scannedText) {
    final parts = scannedText.trim().split(':');
    if (parts.length != 4) return null;
    final [prefix, version, subscriptionId, nonce] = parts;
    if (prefix != _prefix || version != _version) return null;
    if (subscriptionId.isEmpty || nonce.isEmpty) return null;
    return RedeemCode(subscriptionId: subscriptionId, nonce: nonce);
  }
}
