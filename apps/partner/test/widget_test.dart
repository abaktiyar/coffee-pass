import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:coffee_pass_partner/app.dart';
import 'package:coffee_pass_partner/data/redemption_repository.dart';
import 'package:coffee_pass_partner/models/redeem_code.dart';
import 'package:coffee_pass_partner/models/redemption.dart';
import 'package:coffee_pass_partner/state/app_state.dart';

class _FakeCamera extends MobileScannerPlatform {
  _FakeCamera({this.startErrorCode});

  final MobileScannerErrorCode? startErrorCode;
  final _barcodes = StreamController<BarcodeCapture?>.broadcast();
  bool isOn = false;

  void showCode(String code) =>
      _barcodes.add(BarcodeCapture(barcodes: [Barcode(rawValue: code)]));

  @override
  Stream<BarcodeCapture?> get barcodesStream => _barcodes.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const ColoredBox(color: Color(0xFF333333));

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    if (startErrorCode case final errorCode?) {
      throw MobileScannerException(errorCode: errorCode);
    }
    isOn = true;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.unavailable,
      size: Size(1920, 1080),
    );
  }

  @override
  Future<void> stop() async => isOn = false;

  @override
  Future<void> updateScanWindow(Rect? window) async {}

  @override
  Future<void> dispose() async => isOn = false;
}

class _OfflineRepository extends RedemptionRepository {
  _OfflineRepository() : super(networkDelay: Duration.zero);

  @override
  Future<RedeemResult> redeem(RedeemCode code) async =>
      throw Exception('offline');
}

const _customerCode = 'coffeepass:v1:sub_1766140000000000:q3Jx-8_Zt0aLmN1p';

Future<({_FakeCamera camera, AppState state})> _pumpApp(
  WidgetTester tester, {
  _FakeCamera? camera,
  RedemptionRepository? repository,
}) async {
  // iPhone 18 Pro screen, with its status bar and home indicator.
  tester.view
    ..physicalSize = const Size(1206, 2622)
    ..devicePixelRatio = 3
    ..padding = const FakeViewPadding(top: 186, bottom: 102);
  addTearDown(tester.view.reset);
  camera ??= _FakeCamera();
  MobileScannerPlatform.instance = camera;
  final state = AppState(repository: repository ?? RedemptionRepository())
    ..start();
  await tester.pumpWidget(CoffeePassPartnerApp(state: state));
  await _waitForNetwork(tester);
  return (camera: camera, state: state);
}

Future<void> _waitForNetwork(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  // The scanner shares one camera session across controllers; don't let a
  // previous test's session leak into the next.
  setUp(MobileScannerController.resetPlatformSessionOwner);

  testWidgets('a customer code gives out a cup and shows in history', (
    tester,
  ) async {
    final (:camera, :state) = await _pumpApp(tester);
    final cupsBefore = state.todayRedemptions.length;
    expect(camera.isOn, isTrue);
    expect(find.textContaining('Наведите камеру'), findsOneWidget);

    camera.showCode(_customerCode);
    // Shorter than the simulated network.
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Проверяем код…'), findsOneWidget);
    await _waitForNetwork(tester);
    expect(find.text('Можно выдавать'), findsOneWidget);
    expect(find.textContaining('Осталось'), findsOneWidget);

    await tester.tap(find.text('Следующий клиент'));
    await tester.pumpAndSettle();
    expect(find.text('Можно выдавать'), findsNothing);

    await tester.tap(find.text('История'));
    await tester.pumpAndSettle();
    // The camera is off on the other tab. The scanner stops it after the
    // frame, partly outside the test's fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    expect(camera.isOn, isFalse);
    expect(state.todayRedemptions, hasLength(cupsBefore + 1));
    expect(find.text('${cupsBefore + 1}'), findsOneWidget);
    expect(find.textContaining('сегодня'), findsOneWidget);
  });

  testWidgets('the code still in front of the camera is not checked again', (
    tester,
  ) async {
    final (:camera, state: _) = await _pumpApp(tester);
    camera.showCode(_customerCode);
    await _waitForNetwork(tester);
    await tester.tap(find.text('Следующий клиент'));
    await tester.pumpAndSettle();

    camera.showCode(_customerCode);
    await _waitForNetwork(tester);
    expect(find.text('Код уже использован'), findsNothing);
    expect(find.text('Проверяем код…'), findsNothing);
  });

  testWidgets('other QR codes are refused', (tester) async {
    final (:camera, state: _) = await _pumpApp(tester);
    camera.showCode('https://example.com/menu');
    await _waitForNetwork(tester);
    expect(find.text('Это не код Coffee Pass'), findsOneWidget);

    await tester.tap(find.text('Сканировать снова'));
    await tester.pumpAndSettle();
    expect(find.text('Это не код Coffee Pass'), findsNothing);
  });

  testWidgets('a failed check can be retried', (tester) async {
    final (:camera, state: _) = await _pumpApp(
      tester,
      repository: _OfflineRepository(),
    );
    camera.showCode(_customerCode);
    await _waitForNetwork(tester);
    expect(find.text('Не удалось проверить код'), findsOneWidget);

    await tester.tap(find.text('Повторить'));
    await _waitForNetwork(tester);
    expect(find.text('Не удалось проверить код'), findsOneWidget);

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Не удалось проверить код'), findsNothing);

    // The same code can be scanned again.
    camera.showCode(_customerCode);
    await _waitForNetwork(tester);
    expect(find.text('Не удалось проверить код'), findsOneWidget);
  });

  testWidgets('without camera access, asks for it in Settings', (tester) async {
    await _pumpApp(
      tester,
      camera: _FakeCamera(
        startErrorCode: MobileScannerErrorCode.permissionDenied,
      ),
    );
    expect(find.textContaining('Разрешите доступ к камере'), findsOneWidget);
    expect(find.text('Открыть настройки'), findsOneWidget);
  });

  testWidgets('without a camera, debug builds can check test codes', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      camera: _FakeCamera(startErrorCode: MobileScannerErrorCode.unsupported),
    );
    expect(find.text('Камера недоступна.'), findsOneWidget);

    await tester.tap(find.text('Проверить тестовый код'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Новый код клиента'));
    await _waitForNetwork(tester);
    expect(find.text('Можно выдавать'), findsOneWidget);

    await tester.tap(find.text('Следующий клиент'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Проверить тестовый код'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Тот же код ещё раз'));
    await _waitForNetwork(tester);
    expect(find.text('Код уже использован'), findsOneWidget);
  });

  testWidgets('history lists today\'s cups', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('История'));
    await tester.pumpAndSettle();
    expect(find.text('Зерно'), findsOneWidget);
    expect(find.text('Данияр'), findsOneWidget);
    expect(find.textContaining('Лайт · осталось'), findsWidgets);
  });
}
