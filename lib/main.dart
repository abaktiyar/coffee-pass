import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/account_repository.dart';
import 'data/coffee_shop_repository.dart';
import 'data/settings_repository.dart';
import 'data/subscription_repository.dart';
import 'services/location_service.dart';
import 'state/app_state.dart';

void main() {
  // start() uses plugins (storage, location), which need the binding.
  WidgetsFlutterBinding.ensureInitialized();

  final state = AppState(
    accountRepository: AccountRepository(),
    shopRepository: CoffeeShopRepository(),
    subscriptionRepository: SubscriptionRepository(),
    settingsRepository: SettingsRepository(),
    locationService: LocationService(),
  )..start();

  runApp(CoffeePassApp(state: state));
}
