import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart' show Theme;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:coffee_pass/app.dart';
import 'package:coffee_pass/data/account_repository.dart';
import 'package:coffee_pass/data/coffee_shop_repository.dart';
import 'package:coffee_pass/data/settings_repository.dart';
import 'package:coffee_pass/data/subscription_repository.dart';
import 'package:coffee_pass/models/subscription.dart';
import 'package:coffee_pass/services/location_service.dart';
import 'package:coffee_pass/state/app_state.dart';
import 'package:coffee_pass/widgets/app_button.dart';
import 'package:coffee_pass/widgets/shop_card.dart';

class _FakeLocationService extends LocationService {
  _FakeLocationService(this.location);

  final LatLng? location;

  @override
  Future<LatLng?> currentLocation() async => location;
}

final _centralAlmaty = LatLng(43.2380, 76.9450);

Subscription _dailySubscription({required int cupsUsed}) => Subscription(
  id: 'sub_test',
  plan: const SubscriptionPlan(
    id: 'daily',
    title: 'Каждый день',
    cupsPerMonth: 30,
    priceTenge: 24900,
  ),
  expiresAt: DateTime.now().add(const Duration(days: 20)),
  cupsUsed: cupsUsed,
);

Future<void> _pumpApp(
  WidgetTester tester, {
  Subscription? subscription,
  bool isLocationAvailable = true,
  bool isSignedIn = true,
  String? savedThemeMode,
}) async {
  // iPhone 18 Pro screen, with its status bar and home indicator.
  tester.view
    ..physicalSize = const Size(1206, 2622)
    ..devicePixelRatio = 3
    ..padding = const FakeViewPadding(top: 186, bottom: 102);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'signed_in': isSignedIn,
    'theme_mode': ?savedThemeMode,
  });
  final state = AppState(
    accountRepository: AccountRepository(),
    shopRepository: CoffeeShopRepository(),
    subscriptionRepository: SubscriptionRepository(
      activeSubscription: subscription,
    ),
    settingsRepository: SettingsRepository(),
    locationService: _FakeLocationService(
      isLocationAvailable ? _centralAlmaty : null,
    ),
  )..start();
  await tester.pumpWidget(CoffeePassApp(state: state));
  // Let the repositories' simulated delays finish.
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  // The QR tab ticks every second, so pump a fixed time, not pumpAndSettle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('lists coffee shops nearest first', (tester) async {
    await _pumpApp(tester);
    await _openTab(tester, 'Кофейни');

    final cards = tester.widgetList<ShopCard>(find.byType(ShopCard));
    expect(cards.first.shop.name, 'Зерно');
    expect(find.textContaining('710 м'), findsOneWidget);
    expect(find.textContaining('Геопозиция недоступна'), findsNothing);
  });

  testWidgets('hides distances when the location is unavailable', (
    tester,
  ) async {
    await _pumpApp(tester, isLocationAvailable: false);
    await _openTab(tester, 'Кофейни');

    expect(find.byType(ShopCard), findsWidgets);
    expect(find.textContaining(' м'), findsNothing);
    expect(find.textContaining('Геопозиция недоступна'), findsOneWidget);
  });

  testWidgets('search filters the list', (tester) async {
    await _pumpApp(tester);
    await _openTab(tester, 'Кофейни');

    // Tapping first puts the iOS search bar into search mode, as for a user.
    // The bar itself takes this tap to enter search mode, so the tap doesn't
    // land on the field directly.
    await tester.tap(
      find.byType(CupertinoSearchTextField),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoSearchTextField), 'панфилова');
    await tester.pumpAndSettle();
    expect(find.byType(ShopCard), findsOneWidget);
    expect(find.text('Утро на Панфилова'), findsOneWidget);

    await tester.enterText(
      find.byType(CupertinoSearchTextField),
      'несуществующая',
    );
    await tester.pumpAndSettle();
    expect(find.byType(ShopCard), findsNothing);
    expect(find.textContaining('Ничего не найдено'), findsOneWidget);
  });

  testWidgets('tapping a shop opens its details', (tester) async {
    await _pumpApp(tester);
    await _openTab(tester, 'Кофейни');

    await tester.tap(find.text('Зерно'));
    await tester.pumpAndSettle();
    expect(find.text('Входит в подписку'), findsOneWidget);
    expect(find.text('Ежедневно 08:00–22:00'), findsOneWidget);
  });

  testWidgets('tapping a map pin shows the shop card', (tester) async {
    await _pumpApp(tester);
    expect(find.byType(ShopCard), findsNothing);

    await tester.tap(find.byKey(const ValueKey('shop-marker-zerno')));
    await tester.pumpAndSettle();
    expect(find.byType(ShopCard), findsOneWidget);

    await tester.tap(find.byType(ShopCard));
    await tester.pumpAndSettle();
    expect(find.text('Входит в подписку'), findsOneWidget);
  });

  testWidgets('QR tab shows a code and the cups left', (tester) async {
    await _pumpApp(tester, subscription: _dailySubscription(cupsUsed: 8));
    await _openTab(tester, 'QR-код');

    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('Обновится через'), findsOneWidget);
    expect(find.text('22'), findsOneWidget);
    expect(find.text('чашки из 30'), findsOneWidget);
  });

  testWidgets('QR tab without cups left hides the code', (tester) async {
    await _pumpApp(tester, subscription: _dailySubscription(cupsUsed: 30));
    await _openTab(tester, 'QR-код');

    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('Чашки на этот месяц закончились'), findsOneWidget);
    expect(find.text('чашек из 30'), findsOneWidget);
  });

  testWidgets('QR tab without a subscription leads to the plans', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _openTab(tester, 'QR-код');

    expect(find.byType(QrImageView), findsNothing);
    await tester.tap(find.text('Выбрать подписку'));
    // The first frame builds the plans screen, which then loads the plans.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Двойной'), findsOneWidget);
  });

  testWidgets('buying a plan from the profile opens the QR code', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _openTab(tester, 'Профиль');

    await tester.tap(find.text('Оформить подписку'));
    // The first frame builds the plans screen, which then loads the plans.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('24\u00A0900\u00A0₸'), findsOneWidget);
    expect(find.textContaining('Оформить за'), findsNothing);

    await tester.tap(find.text('Каждый день'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Оформить за 24\u00A0900\u00A0₸ в месяц'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Подписка «Каждый день» оформлена'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('чашек из 30'), findsOneWidget);
  });

  testWidgets('the profile shows the plan, which cannot be bought again', (
    tester,
  ) async {
    await _pumpApp(tester, subscription: _dailySubscription(cupsUsed: 8));
    await _openTab(tester, 'Профиль');

    expect(find.text('22 чашки из 30'), findsOneWidget);
    await tester.tap(find.text('Сменить тариф'));
    // The first frame builds the plans screen, which then loads the plans.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Ваш тариф'), findsOneWidget);
    await tester.tap(find.text('Каждый день').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AppButton), findsNothing);

    await tester.tap(find.text('Двойной'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Перейти за 42\u00A0900\u00A0₸ в месяц'), findsOneWidget);
  });

  testWidgets('first launch shows the intro, then the app', (tester) async {
    await _pumpApp(tester, isSignedIn: false);

    expect(find.text('Кофе по подписке'), findsOneWidget);
    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    expect(find.text('Кофейни рядом'), findsOneWidget);

    await tester.tap(find.text('Продолжить'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Карта'), findsOneWidget);
    expect(find.byKey(const ValueKey('shop-marker-zerno')), findsOneWidget);
  });

  testWidgets('signing out returns to the intro', (tester) async {
    await _pumpApp(tester);
    await _openTab(tester, 'Профиль');
    expect(find.text('Алия'), findsOneWidget);

    // Scroll out from under the floating tab bar first.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выйти'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выйти').last);
    await tester.pumpAndSettle();
    expect(find.text('Кофе по подписке'), findsOneWidget);
  });

  testWidgets('a purchase shows up in the payments', (tester) async {
    await _pumpApp(tester);
    await _openTab(tester, 'Профиль');
    await tester.tap(find.text('Оформить подписку'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Лайт'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.textContaining('Оформить за'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));

    await _openTab(tester, 'Профиль');
    await tester.tap(find.text('Платежи'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Подписка «Лайт»'), findsOneWidget);
    expect(find.text('9\u00A0900\u00A0₸'), findsOneWidget);
  });

  testWidgets('every screen renders in dark mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await _pumpApp(tester, subscription: _dailySubscription(cupsUsed: 8));

    for (final tab in ['Кофейни', 'QR-код', 'Профиль', 'Карта']) {
      await _openTab(tester, tab);
    }
    await _openTab(tester, 'Профиль');
    await tester.tap(find.text('Сменить тариф'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ваш тариф'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the appearance setting switches and is remembered', (
    tester,
  ) async {
    Brightness appBrightness() =>
        Theme.of(tester.element(find.text('Профиль').first)).brightness;

    await _pumpApp(tester);
    await _openTab(tester, 'Профиль');
    expect(appBrightness(), Brightness.light);

    await tester.tap(find.text('Тёмное'));
    await tester.pumpAndSettle();
    expect(appBrightness(), Brightness.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'dark');

    // A fresh start with the saved choice opens dark.
    await _pumpApp(tester, savedThemeMode: 'dark');
    expect(appBrightness(), Brightness.dark);
  });
}
