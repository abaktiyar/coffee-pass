import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'screens/sign_in_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/app_button.dart';
import 'widgets/message_view.dart';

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
        home: const _Root(),
      ),
    );
  }
}

/// Sign-in until signed in; then the scanner, once the shop is known.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final shopError = state.shopError;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: !state.isSignedIn
          ? const SignInScreen()
          : state.shop == null && shopError != null
          ? _ShopProblem(message: shopError)
          : const HomeShell(),
    );
  }
}

/// The shop couldn't be loaded: offline, or the account isn't on a team.
class _ShopProblem extends StatelessWidget {
  const _ShopProblem({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    return Scaffold(
      body: SafeArea(
        child: MessageView(
          icon: CupertinoIcons.exclamationmark_circle,
          text: '$message\n\n${state.email}',
          action: Column(
            children: [
              AppButton(label: 'Повторить', onPressed: state.start),
              const SizedBox(height: 12),
              AppButton(
                label: 'Выйти',
                isSecondary: true,
                onPressed: state.signOut,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
