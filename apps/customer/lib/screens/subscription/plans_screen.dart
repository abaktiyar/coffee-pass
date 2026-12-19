import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/backend_error.dart';
import '../../models/subscription.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/message_view.dart';
import '../../widgets/pressable.dart';

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  /// Completes with true if the user subscribed.
  static Future<bool> open(BuildContext context) async {
    final subscribed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const PlansScreen()));
    return subscribed ?? false;
  }

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  late Future<List<SubscriptionPlan>> _plans;
  SubscriptionPlan? _selectedPlan;
  bool _isPurchasing = false;

  @override
  void initState() {
    super.initState();
    _plans = AppScope.read(context).fetchPlans();
  }

  Future<void> _subscribe(SubscriptionPlan plan) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isPurchasing = true);
    try {
      await AppScope.read(context).subscribe(plan);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      messenger.showSnackBar(
        SnackBar(content: Text('Подписка «${plan.title}» оформлена')),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            describeError(
              error,
              fallback: 'Не удалось оформить подписку. Попробуйте ещё раз.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isPurchasing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentPlanId = AppScope.of(context).activeSubscription?.plan.id;
    final selectedPlan = _selectedPlan;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              const CupertinoSliverNavigationBar(largeTitle: Text('Тарифы')),
              SliverPadding(
                // Leaves room for the button that slides in at the bottom.
                padding: EdgeInsets.fromLTRB(16, 8, 16, bottomInset + 88),
                sliver: FutureBuilder(
                  future: _plans,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return SliverFillRemaining(
                        hasScrollBody: false,
                        child: MessageView(
                          icon: CupertinoIcons.wifi_slash,
                          text: 'Не удалось загрузить тарифы.',
                          action: AppButton(
                            label: 'Повторить',
                            onPressed: () => setState(
                              () =>
                                  _plans = AppScope.read(context).fetchPlans(),
                            ),
                          ),
                        ),
                      );
                    }
                    final plans = snapshot.data;
                    if (plans == null) {
                      return const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CupertinoActivityIndicator()),
                      );
                    }
                    return SliverList.separated(
                      itemCount: plans.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final plan = plans[index];
                        final isCurrent = plan.id == currentPlanId;
                        return _PlanCard(
                          plan: plan,
                          isCurrent: isCurrent,
                          isSelected: plan.id == selectedPlan?.id,
                          onTap: isCurrent || _isPurchasing
                              ? null
                              : () => setState(() => _selectedPlan = plan),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: bottomInset + 12,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.4),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: selectedPlan == null
                  ? const SizedBox.shrink()
                  : AppButton(
                      key: const ValueKey('subscribe'),
                      label:
                          '${currentPlanId == null ? 'Оформить' : 'Перейти'} за '
                          '${formatTenge(selectedPlan.priceTenge)} в месяц',
                      isLoading: _isPurchasing,
                      onPressed: () => _subscribe(selectedPlan),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.isCurrent,
    required this.isSelected,
    required this.onTap,
  });

  final SubscriptionPlan plan;
  final bool isCurrent;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final mutedStyle = textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );

    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? colors.primary : Colors.transparent,
            width: 2,
          ),
          boxShadow: isSelected ? AppShadows.raised : AppShadows.card,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Wraps the badge onto its own line when space runs out.
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(plan.title, style: textTheme.titleLarge),
                      if (isCurrent)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colors.secondary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Ваш тариф',
                            style: textTheme.labelMedium?.copyWith(
                              color: colors.secondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatCups(plan.cupsPerMonth)} в месяц',
                    style: mutedStyle,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(formatTenge(plan.priceTenge), style: textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  '${formatTenge(plan.pricePerCupTenge)} за чашку',
                  style: mutedStyle,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
