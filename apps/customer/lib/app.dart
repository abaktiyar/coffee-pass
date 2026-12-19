import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'screens/onboarding/onboarding_screen.dart';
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
      child: ValueListenableBuilder(
        valueListenable: state.themeMode,
        builder: (context, themeMode, _) => MaterialApp(
          title: 'Coffee Pass',
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: themeMode,
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const _Root(),
        ),
      ),
    );
  }
}

/// The intro for signed-out users, the main app once signed in.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: state.isLoadingAccount
          ? const Scaffold()
          : state.user == null
          ? const OnboardingScreen()
          : const HomeShell(),
    );
  }
}
