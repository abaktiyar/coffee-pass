import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/app_button.dart';
import 'sign_in_screen.dart';

/// First-launch intro. The last page explains why the app asks for the
/// location right before iOS shows its permission prompt.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _pages = [
    (
      icon: Icons.local_cafe_rounded,
      title: 'Кофе по подписке',
      text: 'Одна подписка — кофе в кофейнях-партнёрах по всему городу.',
    ),
    (
      icon: CupertinoIcons.qrcode,
      title: 'Просто покажите код',
      text: 'Бариста сканирует QR-код, и чашка списывается автоматически.',
    ),
    (
      icon: CupertinoIcons.location_fill,
      title: 'Кофейни рядом',
      text:
          'Разрешите доступ к геопозиции, чтобы видеть ближайшие кофейни '
          'на карте.',
    ),
  ];

  final _pageController = PageController();
  int _pageIndex = 0;
  bool _isStarting = false;

  bool get _isLastPage => _pageIndex == _pages.length - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) => _pageController.animateToPage(
    index,
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: AnimatedOpacity(
                opacity: _isLastPage ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: CupertinoButton(
                  onPressed: _isLastPage
                      ? null
                      : () => _goToPage(_pages.length - 1),
                  child: const Text('Пропустить'),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (index) => setState(() => _pageIndex = index),
                children: [
                  for (final page in _pages)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 120,
                            height: 120,
                            decoration: BoxDecoration(
                              color: colors.surface,
                              shape: BoxShape.circle,
                              boxShadow: AppShadows.raised,
                            ),
                            child: Icon(
                              page.icon,
                              size: 52,
                              color: colors.secondary,
                            ),
                          ),
                          const SizedBox(height: 40),
                          Text(
                            page.title,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            page.text,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    width: i == _pageIndex ? 22 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: i == _pageIndex
                          ? colors.onSurface
                          : colors.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
              child: AppButton(
                label: _isLastPage ? 'Продолжить' : 'Далее',
                isLoading: _isStarting,
                // Signing in loads the shops, which shows the iOS location
                // prompt that the last page explains.
                onPressed: _isLastPage
                    ? () {
                        final state = AppScope.read(context);
                        if (state.usesEmailSignIn) {
                          SignInScreen.open(context);
                          return;
                        }
                        setState(() => _isStarting = true);
                        state.signIn();
                      }
                    : () => _goToPage(_pageIndex + 1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
