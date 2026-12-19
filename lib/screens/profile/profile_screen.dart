import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/pressable.dart';
import '../subscription/plans_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.onSubscribed});

  final VoidCallback onSubscribed;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final subscription = state.activeSubscription;
    final textTheme = Theme.of(context).textTheme;
    final mutedStyle = textTheme.bodyMedium?.copyWith(
      color: AppColors.textSecondary,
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
                Text(subscription.plan.title, style: textTheme.titleLarge),
                const SizedBox(height: 12),
                Text(
                  '${formatCups(cupsLeft)} из $cupsTotal',
                  style: textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: cupsLeft / cupsTotal,
                    minHeight: 4,
                    color: AppColors.caramel,
                    backgroundColor: AppColors.separator,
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
          const Divider(height: 1, color: AppColors.separator),
          Pressable(
            onTap: openPlans,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Сменить тариф', style: textTheme.bodyLarge),
                  ),
                  const Icon(
                    CupertinoIcons.chevron_right,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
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
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text('Подписка', style: textTheme.titleMedium),
                ),
                DecoratedBox(
                  decoration: cardDecoration,
                  child: subscriptionCard,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
