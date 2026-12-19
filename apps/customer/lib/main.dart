import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config.dart';
import 'data/account_repository.dart';
import 'data/coffee_shop_repository.dart';
import 'data/settings_repository.dart';
import 'data/subscription_repository.dart';
import 'data/supabase_repositories.dart';
import 'services/location_service.dart';
import 'state/app_state.dart';

Future<void> main() async {
  // start() uses plugins (storage, location), which need the binding.
  WidgetsFlutterBinding.ensureInitialized();

  final AppState state;
  if (useSampleData) {
    state = AppState(
      accountRepository: AccountRepository(),
      shopRepository: CoffeeShopRepository(),
      subscriptionRepository: SubscriptionRepository(),
      settingsRepository: SettingsRepository(),
      locationService: LocationService(),
    );
  } else {
    // Restores the saved session, so start() knows who is signed in.
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabasePublishableKey,
    );
    final client = Supabase.instance.client;
    final supabaseState = AppState(
      accountRepository: SupabaseAccountRepository(client),
      shopRepository: SupabaseCoffeeShopRepository(client),
      subscriptionRepository: SupabaseSubscriptionRepository(client),
      settingsRepository: SettingsRepository(),
      locationService: LocationService(),
    );
    // The session can end without the user asking (expired, account removed).
    client.auth.onAuthStateChange.listen((change) {
      if (change.event == AuthChangeEvent.signedOut) {
        supabaseState.forgetSignedOutUser();
      }
    });
    state = supabaseState;
  }

  runApp(CoffeePassApp(state: state..start()));
}
