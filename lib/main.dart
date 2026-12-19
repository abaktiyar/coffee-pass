import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/coffee_shop_repository.dart';
import 'data/subscription_repository.dart';
import 'services/location_service.dart';
import 'state/app_state.dart';

void main() {
  // loadShops() calls the location plugin, which needs the binding.
  WidgetsFlutterBinding.ensureInitialized();

  final state =
      AppState(
          shopRepository: CoffeeShopRepository(),
          subscriptionRepository: SubscriptionRepository(),
          locationService: LocationService(),
        )
        ..loadShops()
        ..loadSubscription();

  runApp(CoffeePassApp(state: state));
}
