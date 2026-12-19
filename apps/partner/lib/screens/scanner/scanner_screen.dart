import 'dart:math';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/redemption.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/app_button.dart';
import '../../widgets/message_view.dart';
import 'scan_result_card.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  /// Null while scanning.
  String? _checkedCode;
  AsyncSnapshot<RedeemResult> _check = const AsyncSnapshot.nothing();

  /// The camera keeps seeing a code after its result is dismissed; this stops
  /// it from being checked again and shown as already used.
  String? _lastScannedCode;

  void _onDetect(BarcodeCapture capture) {
    final scannedText = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .nonNulls
        .firstOrNull;
    if (scannedText == null ||
        _checkedCode != null ||
        scannedText == _lastScannedCode) {
      return;
    }
    _lastScannedCode = scannedText;
    _redeem(scannedText);
  }

  Future<void> _redeem(String code) async {
    setState(() {
      _checkedCode = code;
      _check = const AsyncSnapshot.waiting();
    });
    AsyncSnapshot<RedeemResult> check;
    try {
      final result = await AppScope.read(context).redeem(code);
      check = AsyncSnapshot.withData(ConnectionState.done, result);
    } catch (error) {
      check = AsyncSnapshot.withError(ConnectionState.done, error);
    }
    if (!mounted || _checkedCode != code) return;
    if (check.data is RedeemAccepted) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
    setState(() => _check = check);
  }

  void _dismissResult() => setState(() {
    // A code that couldn't be checked may be scanned again.
    if (_check.hasError) _lastScannedCode = null;
    _checkedCode = null;
  });

  @override
  Widget build(BuildContext context) {
    final checkedCode = _checkedCode;

    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Theme(
        data: buildAppTheme(Brightness.dark),
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Off the widget tree, and so the camera is off, on other tabs.
              if (Visibility.of(context))
                MobileScanner(
                  onDetect: _onDetect,
                  errorBuilder: (context, error) =>
                      _CameraUnavailable(error: error, onTestCode: _redeem),
                  overlayBuilder: (context, constraints) => const _Viewfinder(),
                ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: checkedCode == null
                    ? const SizedBox.shrink()
                    : ColoredBox(
                        key: ValueKey(checkedCode),
                        color: Colors.black.withValues(alpha: 0.6),
                        child: SafeArea(
                          child: Padding(
                            // Clear of the floating tab bar.
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                            child: Center(
                              child: ScanResultCard(
                                check: _check,
                                onRetry: () => _redeem(checkedCode),
                                onDone: _dismissResult,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded square to aim at, with the rest of the camera dimmed.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder();

  static const _windowSize = 260.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final window = Rect.fromCenter(
          // Above the middle, as the tab bar covers the bottom.
          center: Offset(
            constraints.maxWidth / 2,
            constraints.maxHeight / 2 - 40,
          ),
          width: _windowSize,
          height: _windowSize,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _ViewfinderPainter(window)),
            ),
            Positioned(
              left: 32,
              right: 32,
              top: window.bottom + 28,
              child: Text(
                'Наведите камеру на QR-код\nв приложении клиента',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  const _ViewfinderPainter(this.window);

  final Rect window;

  static const _cornerRadius = Radius.circular(32);
  static const _bracketLength = 44.0;

  @override
  void paint(Canvas canvas, Size size) {
    final windowShape = RRect.fromRectAndRadius(window, _cornerRadius);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(windowShape),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.5),
    );

    final bracketAreas = Path();
    for (final corner in [
      window.topLeft,
      window.topRight,
      window.bottomLeft,
      window.bottomRight,
    ]) {
      bracketAreas.addRect(
        Rect.fromCenter(
          center: corner,
          width: _bracketLength * 2,
          height: _bracketLength * 2,
        ),
      );
    }
    canvas
      ..save()
      ..clipPath(bracketAreas)
      ..drawRRect(
        windowShape,
        Paint()
          ..color = AppColors.caramel
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ViewfinderPainter oldDelegate) =>
      oldDelegate.window != window;
}

/// No camera permission, or no camera, as in the iOS Simulator. Debug builds
/// can check test codes instead.
class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable({required this.error, required this.onTestCode});

  final MobileScannerException error;
  final ValueChanged<String> onTestCode;

  static final _random = Random();
  static String? _lastTestCode;

  Future<void> _pickTestCode(BuildContext context) async {
    final lastTestCode = _lastTestCode;
    final code = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: const Text('Тестовый код'),
        message: const Text('Только в отладочной сборке'),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(
              _lastTestCode =
                  'coffeepass:v1:sub_test_${_random.nextInt(1000)}:'
                  '${_random.nextInt(1 << 32).toRadixString(36)}',
            ),
            child: const Text('Новый код клиента'),
          ),
          if (lastTestCode != null)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.of(context).pop(lastTestCode),
              child: const Text('Тот же код ещё раз'),
            ),
          CupertinoActionSheetAction(
            onPressed: () =>
                Navigator.of(context).pop('https://example.com/menu'),
            child: const Text('Чужой QR-код'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
      ),
    );
    if (code != null) onTestCode(code);
  }

  @override
  Widget build(BuildContext context) {
    final isPermissionDenied =
        error.errorCode == MobileScannerErrorCode.permissionDenied;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 72),
        child: MessageView(
          icon: isPermissionDenied
              ? CupertinoIcons.camera_fill
              : CupertinoIcons.exclamationmark_triangle,
          text: isPermissionDenied
              ? 'Разрешите доступ к камере, чтобы сканировать QR-коды '
                    'клиентов.'
              : 'Камера недоступна.',
          action: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isPermissionDenied)
                AppButton(
                  label: 'Открыть настройки',
                  onPressed: () => launchUrl(Uri.parse('app-settings:')),
                ),
              if (kDebugMode) ...[
                if (isPermissionDenied) const SizedBox(height: 12),
                AppButton(
                  label: 'Проверить тестовый код',
                  isSecondary: isPermissionDenied,
                  onPressed: () => _pickTestCode(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
