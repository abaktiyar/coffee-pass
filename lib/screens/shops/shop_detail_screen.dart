import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/coffee_shop.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils/format.dart';
import '../../widgets/open_status.dart';
import '../../widgets/rating.dart';

class ShopDetailScreen extends StatelessWidget {
  const ShopDetailScreen({super.key, required this.shop});

  final CoffeeShop shop;

  static void open(BuildContext context, CoffeeShop shop) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ShopDetailScreen(shop: shop)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final distanceMeters = AppScope.of(context).distanceTo(shop);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(largeTitle: Text(shop.name)),
          SliverSafeArea(
            top: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              sliver: SliverList.list(
                children: [
                  Row(
                    children: [
                      Rating(value: shop.rating),
                      const SizedBox(width: 14),
                      Flexible(
                        child: OpenStatus(
                          shop: shop,
                          style: textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  DecoratedBox(
                    decoration: cardDecoration,
                    child: Column(
                      children: [
                        _InfoRow(
                          icon: CupertinoIcons.placemark,
                          text: shop.address,
                          trailing: distanceMeters == null
                              ? null
                              : formatDistance(distanceMeters),
                        ),
                        const Divider(
                          height: 1,
                          indent: 50,
                          color: AppColors.separator,
                        ),
                        _InfoRow(
                          icon: CupertinoIcons.clock,
                          text:
                              'Ежедневно ${shop.opensAtLabel}–'
                              '${shop.closesAtLabel}',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(shop.description, style: textTheme.bodyLarge),
                  const SizedBox(height: 28),
                  Text('Входит в подписку', style: textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final drink in shop.includedDrinks)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: AppShadows.card,
                          ),
                          child: Text(drink, style: textTheme.bodyMedium),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text, this.trailing});

  final IconData icon;
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final trailing = this.trailing;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.espresso),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: textTheme.bodyLarge)),
          if (trailing != null)
            Text(
              trailing,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
