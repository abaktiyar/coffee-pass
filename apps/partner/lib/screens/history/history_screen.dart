import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/redemption.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/app_button.dart';
import '../../widgets/message_view.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final redemptions = state.todayRedemptions;
    final theme = Theme.of(context);

    final Widget content;
    if (redemptions.isEmpty && state.isLoadingHistory) {
      content = const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CupertinoActivityIndicator()),
      );
    } else if (redemptions.isEmpty && state.historyError != null) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: MessageView(
          icon: CupertinoIcons.wifi_slash,
          text: state.historyError!,
          action: AppButton(label: 'Повторить', onPressed: state.loadHistory),
        ),
      );
    } else if (redemptions.isEmpty) {
      content = const SliverFillRemaining(
        hasScrollBody: false,
        child: MessageView(
          icon: Icons.local_cafe_outlined,
          text: 'Сегодня ещё не было чашек по подписке.',
        ),
      );
    } else {
      content = SliverList.list(
        children: [
          _TodaySummary(cupCount: redemptions.length),
          const SizedBox(height: 28),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 10),
            child: Text('Сегодня', style: theme.textTheme.titleMedium),
          ),
          DecoratedBox(
            decoration: cardDecoration(context),
            child: Column(
              children: [
                for (final (index, redemption) in redemptions.indexed) ...[
                  if (index > 0) const Divider(height: 1, indent: 68),
                  _RedemptionRow(redemption: redemption),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return CustomScrollView(
      // Pull-to-refresh works even when the list is short.
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        CupertinoSliverNavigationBar(
          largeTitle: const Text('История'),
          transitionBetweenRoutes: false,
          trailing: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: () => _confirmSignOut(context),
            child: const Text('Выйти'),
          ),
        ),
        CupertinoSliverRefreshControl(onRefresh: state.loadHistory),
        SliverSafeArea(
          top: false,
          sliver: SliverPadding(
            // Clear of the floating tab bar.
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            sliver: content,
          ),
        ),
      ],
    );
  }
}

Future<void> _confirmSignOut(BuildContext context) async {
  final state = AppScope.read(context);
  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: const Text('Выйти из аккаунта?'),
      content: Text(state.email),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Отмена'),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Выйти'),
        ),
      ],
    ),
  );
  if (confirmed ?? false) await state.signOut();
}

class _TodaySummary extends StatelessWidget {
  const _TodaySummary({required this.cupCount});

  final int cupCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shop = AppScope.of(context).shop;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (shop != null) ...[
            Text(shop.name, style: theme.textTheme.titleMedium),
            Text(shop.address, style: mutedStyle),
            const SizedBox(height: 16),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('$cupCount', style: theme.textTheme.headlineSmall),
              const SizedBox(width: 8),
              Text(
                '${pluralRu(cupCount, 'чашка', 'чашки', 'чашек')} сегодня',
                style: mutedStyle,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RedemptionRow extends StatelessWidget {
  const _RedemptionRow({required this.redemption});

  final Redemption redemption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: colors.secondary,
            child: Text(
              redemption.customerName.characters.first,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.onSecondary,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  redemption.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                Text(
                  '${redemption.planTitle} · осталось '
                  '${redemption.cupsLeft} из ${redemption.cupsPerMonth}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mutedStyle,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(formatTime(redemption.redeemedAt), style: mutedStyle),
        ],
      ),
    );
  }
}
