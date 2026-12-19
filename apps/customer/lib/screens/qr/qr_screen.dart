import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/backend_error.dart';
import '../../models/redeem_token.dart';
import '../../models/subscription.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/message_view.dart';
import '../subscription/plans_screen.dart';

/// The code panel is always white so the code scans reliably, so its text
/// uses fixed colors in dark mode too.
const _codePanelMutedColor = Color(0xFF8A8A8E);

/// The one-time code the user shows at the counter to get a cup.
class QrScreen extends StatefulWidget {
  const QrScreen({super.key});

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  RedeemToken? _token;
  bool _isIssuingToken = false;
  bool _tokenFailed = false;
  String? _tokenError;

  /// Asks the server every few seconds whether the barista has used the code
  /// on screen, so the cups update and a fresh code appears right away.
  int _ticks = 0;
  bool _isCheckingToken = false;

  /// Ticks every second while this tab is visible: updates the countdown and
  /// replaces the token when it expires.
  Timer? _clock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isVisible = Visibility.of(context);
    if (isVisible == (_clock != null)) return;
    _clock?.cancel();
    _clock = null;
    if (isVisible) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _tick();
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _tick() {
    final subscription = AppScope.read(context).activeSubscription;
    final token = _token;
    final needsToken =
        subscription != null &&
        subscription.cupsLeft > 0 &&
        (token == null ||
            token.subscriptionId != subscription.id ||
            !token.isValidAt(DateTime.now()));
    if (needsToken && !_isIssuingToken && !_tokenFailed) _issueToken();
    if (!needsToken && token != null && ++_ticks % 3 == 0) _checkToken(token);
    setState(() {});
  }

  Future<void> _issueToken() async {
    setState(() {
      _isIssuingToken = true;
      _tokenFailed = false;
      _tokenError = null;
    });
    try {
      final token = await AppScope.read(context).issueRedeemToken();
      if (mounted) setState(() => _token = token);
    } catch (error) {
      if (mounted) {
        setState(() {
          _tokenFailed = true;
          _tokenError = describeError(
            error,
            fallback: 'Не удалось получить код',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _isIssuingToken = false);
    }
  }

  Future<void> _checkToken(RedeemToken token) async {
    if (_isCheckingToken) return;
    _isCheckingToken = true;
    final state = AppScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (await state.checkRedeemed(token) && mounted && _token == token) {
        HapticFeedback.mediumImpact();
        messenger.showSnackBar(
          const SnackBar(content: Text('Чашка списана. Приятного кофе!')),
        );
        // The next tick asks for a new code, if a cup is left for today.
        setState(() => _token = null);
      }
    } catch (_) {
      // Offline for a moment: the next check will tell.
    } finally {
      _isCheckingToken = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final subscription = state.activeSubscription;
    final textTheme = Theme.of(context).textTheme;

    final Widget content;
    if (subscription == null && state.isLoadingSubscription) {
      content = const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CupertinoActivityIndicator()),
      );
    } else if (subscription == null && state.subscriptionError != null) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: MessageView(
          icon: CupertinoIcons.wifi_slash,
          text: state.subscriptionError!,
          action: AppButton(
            label: 'Повторить',
            onPressed: state.loadSubscription,
          ),
        ),
      );
    } else if (subscription == null) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: MessageView(
          icon: CupertinoIcons.qrcode,
          text: 'Оформите подписку, чтобы получать кофе по QR-коду.',
          action: AppButton(
            label: 'Выбрать подписку',
            onPressed: () => PlansScreen.open(context),
          ),
        ),
      );
    } else {
      final hasCups = subscription.cupsLeft > 0;
      content = SliverList.list(
        children: [
          _Pass(
            subscription: subscription,
            code: hasCups
                ? _buildCode(textTheme)
                : _buildNoCupsLeft(subscription, textTheme),
            footnote: _buildFootnote(),
          ),
          const SizedBox(height: 20),
          if (hasCups)
            Text(
              'Покажите код бариста',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          else
            AppButton(
              label: 'Сменить тариф',
              isSecondary: true,
              onPressed: () => PlansScreen.open(context),
            ),
        ],
      );
    }

    return CustomScrollView(
      slivers: [
        const CupertinoSliverNavigationBar(
          largeTitle: Text('QR-код'),
          transitionBetweenRoutes: false,
        ),
        SliverSafeArea(
          top: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            sliver: content,
          ),
        ),
      ],
    );
  }

  Widget _buildCode(TextTheme textTheme) {
    final token = _token;
    final isValid = token != null && token.isValidAt(DateTime.now());

    if (token != null && (isValid || _isIssuingToken)) {
      return Stack(
        alignment: Alignment.center,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: AnimatedOpacity(
              key: ValueKey(token.value),
              // An expired code fades while the new one loads.
              opacity: isValid ? 1 : 0.1,
              duration: const Duration(milliseconds: 200),
              child: QrImageView(
                data: token.value,
                padding: EdgeInsets.zero,
                semanticsLabel: 'QR-код для получения кофе',
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: AppColors.espresso,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: AppColors.espresso,
                ),
              ),
            ),
          ),
          if (!isValid)
            const CupertinoActivityIndicator(color: _codePanelMutedColor),
        ],
      );
    }
    if (_tokenFailed) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              _tokenError ?? 'Не удалось получить код',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.espresso),
            ),
          ),
          CupertinoButton(
            onPressed: _issueToken,
            child: const Text(
              'Повторить',
              style: TextStyle(color: AppColors.espressoLight),
            ),
          ),
        ],
      );
    }
    return const Center(
      child: CupertinoActivityIndicator(color: _codePanelMutedColor),
    );
  }

  Widget _buildNoCupsLeft(Subscription subscription, TextTheme textTheme) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Чашки на этот месяц закончились',
          textAlign: TextAlign.center,
          style: textTheme.titleMedium?.copyWith(color: AppColors.espresso),
        ),
        const SizedBox(height: 6),
        Text(
          'Новые появятся ${formatDate(subscription.expiresAt)}',
          style: textTheme.bodySmall?.copyWith(color: _codePanelMutedColor),
        ),
      ],
    );
  }

  String _buildFootnote() {
    final token = _token;
    final now = DateTime.now();
    if (token != null && token.isValidAt(now)) {
      return 'Обновится через ${token.expiresAt.difference(now).inSeconds} с';
    }
    return _isIssuingToken ? 'Обновляем код…' : '';
  }
}

/// A dark, Wallet-style card with the code on a white panel.
class _Pass extends StatelessWidget {
  const _Pass({
    required this.subscription,
    required this.code,
    required this.footnote,
  });

  final Subscription subscription;
  final Widget code;
  final String footnote;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mutedStyle = textTheme.bodySmall?.copyWith(
      color: Colors.white.withValues(alpha: 0.65),
    );
    final cupsLeft = subscription.cupsLeft;
    final cupsTotal = subscription.plan.cupsPerMonth;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.espressoLight, AppColors.espresso],
        ),
        borderRadius: BorderRadius.all(Radius.circular(28)),
        boxShadow: AppShadows.raised,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'COFFEE PASS',
                style: textTheme.labelMedium?.copyWith(
                  color: AppColors.caramel,
                  letterSpacing: 1.6,
                ),
              ),
              const Spacer(),
              Text(
                subscription.plan.title,
                style: textTheme.labelMedium?.copyWith(color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            height: 264,
            padding: const EdgeInsets.all(20),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: code,
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$cupsLeft',
                style: textTheme.headlineSmall?.copyWith(color: Colors.white),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${pluralRu(cupsLeft, 'чашка', 'чашки', 'чашек')} '
                  'из $cupsTotal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mutedStyle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: cupsLeft / cupsTotal,
              minHeight: 4,
              color: AppColors.caramel,
              backgroundColor: Colors.white.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Действует до ${formatDate(subscription.expiresAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mutedStyle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  footnote,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: mutedStyle,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
