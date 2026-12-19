import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/redeem_code.dart';
import '../models/redemption.dart';
import '../models/shop.dart';
import 'account_repository.dart';
import 'backend_error.dart';
import 'redemption_repository.dart';

// The repositories backed by the Supabase project in backend/. What each call
// returns is listed in backend/README.md.

/// Email and password. Staff accounts are made by the Coffee Pass team, who
/// then add them to a shop's team.
class SupabaseAccountRepository implements AccountRepository {
  SupabaseAccountRepository(this._client);

  final SupabaseClient _client;

  /// The session survives restarts (Supabase stores it on the device).
  @override
  bool get isSignedIn => _client.auth.currentSession != null;

  @override
  String get email => _client.auth.currentUser?.email ?? '';

  @override
  Future<void> signIn({required String email, required String password}) =>
      _client.auth.signInWithPassword(email: email.trim(), password: password);

  @override
  Future<void> signOut() => _client.auth.signOut();
}

/// The barista's shop, its cups today, and redeeming customers' codes.
class SupabaseRedemptionRepository implements RedemptionRepository {
  SupabaseRedemptionRepository(this._client);

  final SupabaseClient _client;

  /// The shop this account works at. Someone on two shops' teams works at
  /// the first for now; the backend needs to be told which (p_cafe_id).
  String? _shopId;

  @override
  Future<Shop> fetchShop() async {
    _shopId = null; // another account may have signed in since
    final shops = await _client.rpc<List<dynamic>>('my_cafes');
    if (shops.isEmpty) {
      throw const BackendException(
        'Этот аккаунт пока не привязан к кофейне. Попросите команду '
        'Coffee Pass добавить вас.',
      );
    }
    final shop = shops.first as Map<String, dynamic>;
    _shopId = shop['id'] as String;
    return Shop(name: shop['name'] as String, address: shop['address'] as String);
  }

  Future<String> _shop() async {
    if (_shopId == null) await fetchShop();
    return _shopId!;
  }

  /// Newest first. Cups the team later refunded are left out.
  @override
  Future<List<Redemption>> fetchTodayRedemptions() async {
    final rows = await _client.rpc<List<dynamic>>(
      'cafe_today',
      params: {'p_cafe_id': await _shop()},
    );
    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        if (row['status'] == 'confirmed')
          Redemption(
            customerName: row['customer_name'] as String,
            planTitle: row['plan_title'] as String,
            cupsLeft: row['cups_left'] as int,
            cupsPerMonth: row['cups_total'] as int,
            redeemedAt: DateTime.parse(row['redeemed_at'] as String).toLocal(),
          ),
    ];
  }

  /// The server checks every rule and takes the cup in one step. Its refusals
  /// come back as [RedeemRejected]; anything else (no internet) is thrown.
  @override
  Future<RedeemResult> redeem(RedeemCode code) async {
    final Map<String, dynamic> json;
    try {
      json = await _client.rpc<Map<String, dynamic>>(
        'redeem',
        params: {'p_code': code.value, 'p_cafe_id': await _shop()},
      );
    } on PostgrestException catch (error) {
      final reason = switch (error.message) {
        'QR_NOT_FOUND' => RejectionReason.notCoffeePass,
        'QR_USED' => RejectionReason.alreadyUsed,
        'QR_EXPIRED' => RejectionReason.expired,
        'NO_CUPS_LEFT' => RejectionReason.noCupsLeft,
        'NO_ACTIVE_SUBSCRIPTION' => RejectionReason.noSubscription,
        'DAILY_LIMIT' => RejectionReason.dailyLimit,
        'CAFE_PAUSED' => RejectionReason.shopPaused,
        _ => null,
      };
      if (reason == null) rethrow;
      return RedeemRejected(reason);
    }
    return RedeemAccepted(
      Redemption(
        customerName: json['customer_name'] as String,
        planTitle: json['plan_title'] as String,
        cupsLeft: json['cups_left'] as int,
        cupsPerMonth: json['cups_total'] as int,
        redeemedAt: DateTime.parse(json['redeemed_at'] as String).toLocal(),
      ),
    );
  }
}
