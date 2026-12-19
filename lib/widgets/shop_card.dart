import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/coffee_shop.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'open_status.dart';
import 'pressable.dart';
import 'rating.dart';

class ShopCard extends StatelessWidget {
  const ShopCard({
    super.key,
    required this.shop,
    required this.distanceMeters,
    required this.onTap,
  });

  final CoffeeShop shop;
  final double? distanceMeters;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final distanceMeters = this.distanceMeters;

    return Pressable(
      onTap: onTap,
      child: Container(
        decoration: cardDecoration,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    shop.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium,
                  ),
                ),
                Rating(value: shop.rating),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              shop.address,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OpenStatus(shop: shop)),
                if (distanceMeters != null) ...[
                  const Icon(
                    CupertinoIcons.location_fill,
                    size: 12,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    formatDistance(distanceMeters),
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
