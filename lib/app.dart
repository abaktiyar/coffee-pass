import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'state/app_state.dart';
import 'theme.dart';

class CoffeePassApp extends StatelessWidget {
  const CoffeePassApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    // Above MaterialApp so that pushed routes can read the state too.
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'Coffee Pass',
        theme: buildAppTheme(),
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const HomeShell(),
      ),
    );
  }
}
