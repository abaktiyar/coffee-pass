import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'state/app_state.dart';
import 'theme.dart';

class CoffeePassPartnerApp extends StatelessWidget {
  const CoffeePassPartnerApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'Coffee Pass для кофеен',
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const HomeShell(),
      ),
    );
  }
}
