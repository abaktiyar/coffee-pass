import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/redemption.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_button.dart';

class ScanResultCard extends StatelessWidget {
  const ScanResultCard({
    super.key,
    required this.check,
    required this.onRetry,
    required this.onDone,
  });

  final AsyncSnapshot<RedeemResult> check;
  final VoidCallback onRetry;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final Widget content = switch (check) {
      AsyncSnapshot(hasError: true) => _Problem(
        icon: CupertinoIcons.wifi_slash,
        title: 'Не удалось проверить код',
        text: 'Проверьте подключение к интернету.',
        actions: [
          AppButton(label: 'Повторить', onPressed: onRetry),
          const SizedBox(height: 12),
          AppButton(label: 'Отмена', isSecondary: true, onPressed: onDone),
        ],
      ),
      AsyncSnapshot(data: RedeemAccepted(:final redemption)) => _Accepted(
        redemption: redemption,
        onDone: onDone,
      ),
      AsyncSnapshot(data: RedeemRejected(:final reason)) => _Problem(
        icon: CupertinoIcons.xmark,
        title: reason.title,
        text: reason.hint,
        actions: [AppButton(label: 'Сканировать снова', onPressed: onDone)],
      ),
      _ => const _Checking(),
    };

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: cardDecoration(context).copyWith(
          borderRadius: const BorderRadius.all(Radius.circular(28)),
          boxShadow: AppShadows.raised,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: KeyedSubtree(key: ValueKey(check), child: content),
        ),
      ),
    );
  }
}

class _Checking extends StatelessWidget {
  const _Checking();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CupertinoActivityIndicator(radius: 14),
          const SizedBox(height: 16),
          Text(
            'Проверяем код…',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Accepted extends StatelessWidget {
  const _Accepted({required this.redemption, required this.onDone});

  final Redemption redemption;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final cupsLeft = redemption.cupsLeft;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _StatusIcon(
          icon: CupertinoIcons.checkmark_alt,
          color: AppColors.accepted,
        ),
        const SizedBox(height: 16),
        Text(
          'Можно выдавать',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(redemption.customerName, style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text('Подписка «${redemption.planTitle}»', style: mutedStyle),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: cupsLeft / redemption.cupsPerMonth,
                  minHeight: 4,
                  color: AppColors.caramel,
                  backgroundColor: theme.colorScheme.outlineVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                cupsLeft == 0
                    ? 'Это последняя чашка в этом месяце'
                    : 'Осталось ${formatCups(cupsLeft)} '
                          'из ${redemption.cupsPerMonth}',
                style: mutedStyle,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppButton(label: 'Следующий клиент', onPressed: onDone),
      ],
    );
  }
}

/// A rejected code, or one that couldn't be checked.
class _Problem extends StatelessWidget {
  const _Problem({
    required this.icon,
    required this.title,
    required this.text,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StatusIcon(icon: icon, color: AppColors.rejected),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        ...actions,
      ],
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 80,
      height: 80,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(icon, size: 40, color: Colors.white),
    );
  }
}

extension on RejectionReason {
  String get title => switch (this) {
    RejectionReason.notCoffeePass => 'Это не код Coffee Pass',
    RejectionReason.alreadyUsed => 'Код уже использован',
    RejectionReason.noCupsLeft => 'Чашки закончились',
    RejectionReason.expired => 'Код устарел',
    RejectionReason.noSubscription => 'Подписка не активна',
    RejectionReason.dailyLimit => 'На сегодня хватит',
    RejectionReason.shopPaused => 'Приём на паузе',
  };

  String get hint => switch (this) {
    RejectionReason.notCoffeePass =>
      'Попросите клиента открыть вкладку «QR-код» в приложении Coffee Pass.',
    RejectionReason.alreadyUsed =>
      'Каждый код действует один раз. Попросите клиента показать новый.',
    RejectionReason.noCupsLeft =>
      'Чашки на этот месяц закончились. Клиент может сменить тариф '
          'в приложении.',
    RejectionReason.expired =>
      'Код действует минуту. Попросите клиента показать новый: приложение '
          'обновляет его само.',
    RejectionReason.noSubscription =>
      'У клиента закончилась или отменена подписка. Её можно оформить '
          'в приложении.',
    RejectionReason.dailyLimit =>
      'По подписке — не больше двух чашек в день. Приходите завтра!',
    RejectionReason.shopPaused =>
      'Приём подписчиков в этой кофейне сейчас на паузе. Обратитесь '
          'к команде Coffee Pass.',
  };
}
