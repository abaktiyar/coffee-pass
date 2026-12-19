import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import 'package:supabase_flutter/supabase_flutter.dart' as auth show User;

import '../models/coffee_shop.dart';
import '../models/payment.dart';
import '../models/redeem_token.dart';
import '../models/subscription.dart';
import '../models/user.dart';
import 'account_repository.dart';
import 'backend_error.dart';
import 'coffee_shop_repository.dart';
import 'subscription_repository.dart';

// The repositories backed by the Supabase project in backend/. What each call
// returns is listed in backend/README.md.

/// Email and password accounts.
class SupabaseAccountRepository implements AccountRepository {
  SupabaseAccountRepository(this._client);

  final SupabaseClient _client;

  @override
  bool get usesEmailSignIn => true;

  /// The session survives restarts (Supabase stores it on the device).
  @override
  Future<User?> fetchCurrentUser() async {
    final authUser = _client.auth.currentUser;
    if (authUser == null) return null;
    try {
      final row = await _client
          .from('profiles')
          .select('full_name')
          .eq('id', authUser.id)
          .maybeSingle();
      return _user(authUser, row?['full_name'] as String?);
    } catch (_) {
      // Offline at launch: still open the app; the name comes from sign-up.
      return _user(authUser, null);
    }
  }

  @override
  Future<User> signIn({String email = '', String password = ''}) async {
    final response = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    return (await fetchCurrentUser()) ?? _user(response.user!, null);
  }

  @override
  Future<User> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      // The database copies it into the profile (handle_new_user).
      data: {'full_name': name.trim()},
    );
    if (response.session == null) {
      // The project asks new users to confirm their email first.
      throw BackendException(
        'Мы отправили письмо на ${email.trim()}. Откройте ссылку в нём, '
        'затем войдите.',
      );
    }
    return _user(response.user!, name.trim());
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  /// Deletes the account on the server, then forgets the session here.
  @override
  Future<void> deleteAccount() async {
    await _client.rpc<void>('delete_account');
    try {
      await _client.auth.signOut();
    } catch (_) {
      // The server no longer knows this session; it is cleared locally anyway.
    }
  }

  static User _user(auth.User authUser, String? fullName) {
    final email = authUser.email ?? '';
    final metadataName = authUser.userMetadata?['full_name'] as String?;
    final name = [fullName, metadataName, email.split('@').first]
        .map((value) => value?.trim() ?? '')
        .firstWhere((value) => value.isNotEmpty, orElse: () => 'Гость');
    return User(name: name, contact: email);
  }
}

/// Partner coffee shops, as the team entered them.
class SupabaseCoffeeShopRepository implements CoffeeShopRepository {
  SupabaseCoffeeShopRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<CoffeeShop>> fetchShops() async {
    final rows = await _client
        .from('cafes')
        .select(
          'id, name, address, lat, lng, rating, opens_hour, closes_hour, '
          'description, included_drinks',
        )
        .not('lat', 'is', null)
        .order('name');
    return [
      for (final row in rows)
        CoffeeShop(
          id: row['id'] as String,
          name: row['name'] as String,
          address: row['address'] as String,
          location: LatLng(
            (row['lat'] as num).toDouble(),
            (row['lng'] as num).toDouble(),
          ),
          rating: (row['rating'] as num?)?.toDouble() ?? 0,
          opensAtHour: row['opens_hour'] as int,
          closesAtHour: row['closes_hour'] as int,
          description: row['description'] as String,
          includedDrinks: List<String>.from(row['included_drinks'] as List),
        ),
    ];
  }
}

/// Plans, the user's subscription, payments and QR codes.
class SupabaseSubscriptionRepository implements SubscriptionRepository {
  SupabaseSubscriptionRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SubscriptionPlan>> fetchPlans() async {
    final rows = await _client
        .from('plans')
        .select('id, title, cups_per_month, price_kzt')
        .eq('active', true)
        .order('sort');
    return [for (final row in rows) _plan(row)];
  }

  @override
  Future<Subscription?> fetchActiveSubscription() async {
    final json = await _client.rpc<Map<String, dynamic>?>('my_subscription');
    return json == null ? null : _subscription(json);
  }

  @override
  Future<List<Payment>> fetchPayments() async {
    final rows = await _client.rpc<List<dynamic>>('my_payments');
    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        Payment(
          planTitle: row['plan_title'] as String,
          amountTenge: row['amount_kzt'] as int,
          paidAt: DateTime.parse(row['paid_at'] as String).toLocal(),
        ),
    ];
  }

  /// No payment provider yet: the server starts the plan in test mode (see
  /// purchase_subscription in the backend) and refuses once that is off.
  @override
  Future<Subscription> purchase(SubscriptionPlan plan) async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'purchase_subscription',
      params: {'p_plan_id': plan.id},
    );
    return _subscription(json);
  }

  /// The server makes the code; the barista's app checks it with the server.
  /// The expiry comes from the server's seconds_left, not the phone's clock.
  @override
  Future<RedeemToken> issueRedeemToken(Subscription subscription) async {
    final json = await _client.rpc<Map<String, dynamic>>('issue_qr');
    final now = DateTime.now();
    return RedeemToken(
      value: json['code'] as String,
      subscriptionId: json['subscription_id'] as String,
      issuedAt: now,
      expiresAt: now.add(Duration(seconds: json['seconds_left'] as int)),
    );
  }

  @override
  Future<bool> isRedeemed(RedeemToken token) async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'qr_status',
      params: {'p_code': token.value},
    );
    return json['used'] as bool;
  }

  static SubscriptionPlan _plan(Map<String, dynamic> json) => SubscriptionPlan(
    id: json['id'] as String,
    title: json['title'] as String,
    cupsPerMonth: json['cups_per_month'] as int,
    priceTenge: json['price_kzt'] as int,
  );

  /// The team can add cups to a subscription, so its own total is used for
  /// "N из M" rather than the plan's.
  static Subscription _subscription(Map<String, dynamic> json) {
    final plan = _plan(json['plan'] as Map<String, dynamic>);
    final cupsTotal = json['cups_total'] as int;
    return Subscription(
      id: json['id'] as String,
      plan: SubscriptionPlan(
        id: plan.id,
        title: plan.title,
        cupsPerMonth: cupsTotal,
        priceTenge: plan.priceTenge,
      ),
      expiresAt: DateTime.parse(json['ends_at'] as String).toLocal(),
      cupsUsed: cupsTotal - (json['cups_left'] as int),
    );
  }
}
