import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/redemption_repository.dart';
import 'state/app_state.dart';

void main() {
  final state = AppState(repository: RedemptionRepository())..start();
  runApp(CoffeePassPartnerApp(state: state));
}
