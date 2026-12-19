import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/backend_error.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/pressable.dart';
import '../subscription/plans_screen.dart';
import 'payments_screen.dart';

// Placeholders: replace with the real contacts and documents before release.
final _supportEmail = Uri(scheme: 'mailto', path: 'support@example.com');
final _privacyPolicyUrl = Uri.parse('https://example.com/privacy');
final _termsUrl = Uri.parse('https://example.com/terms');

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.onSubscribed});

  final VoidCallback onSubscribed;

  Future<void> _openLink(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Не удалось открыть ссылку')),
      );
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
  }) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final subscription = state.activeSubscription;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );

    Future<void> openPlans() async {
      if (await PlansScreen.open(context)) onSubscribed();
    }

    final Widget subscriptionCard;
    if (subscription == null && state.isLoadingSubscription) {
      subscriptionCard = const Padding(
        padding: EdgeInsets.all(32),
        child: CupertinoActivityIndicator(),
      );
    } else if (subscription == null) {
      subscriptionCard = Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              state.subscriptionError ?? 'У вас пока нет подписки',
              style: mutedStyle,
            ),
            const SizedBox(height: 16),
            if (state.subscriptionError != null)
              AppButton(
                label: 'Повторить',
                isSecondary: true,
                onPressed: state.loadSubscription,
              )
            else
              AppButton(label: 'Оформить подписку', onPressed: openPlans),
          ],
        ),
      );
    } else {
      final cupsLeft = subscription.cupsLeft;
      final cupsTotal = subscription.plan.cupsPerMonth;
      subscriptionCard = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subscription.plan.title,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  '${formatCups(cupsLeft)} из $cupsTotal',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: cupsLeft / cupsTotal,
                    minHeight: 4,
                    color: AppColors.caramel,
                    backgroundColor: colors.outlineVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Действует до ${formatDate(subscription.expiresAt)}',
                  style: mutedStyle,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _Row(label: 'Сменить тариф', onTap: openPlans),
        ],
      );
    }

    return CustomScrollView(
      slivers: [
        const CupertinoSliverNavigationBar(
          largeTitle: Text('Профиль'),
          transitionBetweenRoutes: false,
        ),
        SliverSafeArea(
          top: false,
          sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            sliver: SliverList.list(
              children: [
                if (user != null)
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: colors.secondary,
                        child: Text(
                          user.name.characters.first,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name, style: theme.textTheme.titleLarge),
                          const SizedBox(height: 2),
                          Text(user.contact, style: mutedStyle),
                        ],
                      ),
                    ],
                  ),
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text('Подписка', style: theme.textTheme.titleMedium),
                ),
                DecoratedBox(
                  decoration: cardDecoration(context),
                  child: subscriptionCard,
                ),
                const SizedBox(height: 24),
                DecoratedBox(
                  decoration: cardDecoration(context),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Оформление', style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 12),
                        ValueListenableBuilder(
                          valueListenable: state.themeMode,
                          builder: (context, themeMode, _) =>
                              CupertinoSlidingSegmentedControl<ThemeMode>(
                                groupValue: themeMode,
                                onValueChanged: (mode) {
                                  if (mode == null) return;
                                  HapticFeedback.selectionClick();
                                  state.setThemeMode(mode);
                                },
                                children: const {
                                  ThemeMode.system: Text('Авто'),
                                  ThemeMode.light: Text('Светлое'),
                                  ThemeMode.dark: Text('Тёмное'),
                                },
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                _Group(
                  rows: [
                    _Row(
                      icon: CupertinoIcons.creditcard,
                      label: 'Платежи',
                      onTap: () => PaymentsScreen.open(context),
                    ),
                    _Row(
                      icon: CupertinoIcons.chat_bubble,
                      label: 'Поддержка',
                      onTap: () => _openLink(context, _supportEmail),
                    ),
                    _Row(
                      icon: CupertinoIcons.lock,
                      label: 'Политика конфиденциальности',
                      onTap: () => _openLink(context, _privacyPolicyUrl),
                    ),
                    _Row(
                      icon: CupertinoIcons.doc_text,
                      label: 'Условия использования',
                      onTap: () => _openLink(context, _termsUrl),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _Group(
                  rows: [
                    _Row(
                      label: 'Выйти',
                      isDestructive: true,
                      onTap: () async {
                        if (await _confirm(
                          context,
                          title: 'Выйти из аккаунта?',
                          message: 'Подписка сохранится, войти можно снова.',
                          action: 'Выйти',
                        )) {
                          await state.signOut();
                        }
                      },
                    ),
                    _Row(
                      label: 'Удалить аккаунт',
                      isDestructive: true,
                      onTap: () async {
                        if (await _confirm(
                          context,
                          title: 'Удалить аккаунт?',
                          message:
                              'Аккаунт и подписка будут удалены. Записи об '
                              'оплатах останутся без ваших данных — их нужно '
                              'хранить для бухгалтерии. Это нельзя отменить.',
                          action: 'Удалить',
                        )) {
                          if (!context.mounted) return;
                          final messenger = ScaffoldMessenger.of(context);
                          try {
                            await state.deleteAccount();
                          } catch (error) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  describeError(
                                    error,
                                    fallback:
                                        'Не удалось удалить аккаунт. '
                                        'Проверьте интернет.',
                                  ),
                                ),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A card of rows separated by hairlines, like an iOS Settings section.
class _Group extends StatelessWidget {
  const _Group({required this.rows});

  final List<_Row> rows;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: cardDecoration(context),
      child: Column(
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0) const Divider(height: 1, indent: 16),
            row,
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.onTap,
    this.icon,
    this.isDestructive = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = this.icon;
    return Pressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: colors.onSurface),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: isDestructive ? colors.error : null,
                ),
              ),
            ),
            if (!isDestructive)
              Icon(
                CupertinoIcons.chevron_right,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}
