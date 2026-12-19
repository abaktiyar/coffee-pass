import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config.dart';
import 'data/redemption_repository.dart';
import 'data/supabase_repositories.dart';
import 'state/app_state.dart';

Future<void> main() async {
  if (useSampleData) {
    final state = AppState(repository: RedemptionRepository())..start();
    runApp(CoffeePassPartnerApp(state: state));
    return;
  }

  // Restores the saved session, so start() knows who is signed in.
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabasePublishableKey);
  final client = Supabase.instance.client;
  final state = AppState(
    repository: SupabaseRedemptionRepository(client),
    account: SupabaseAccountRepository(client),
  );
  // The session can end without the barista asking (expired, account removed).
  client.auth.onAuthStateChange.listen((change) {
    if (change.event == AuthChangeEvent.signedOut) state.forgetSignedOutUser();
  });
  runApp(CoffeePassPartnerApp(state: state..start()));
}
