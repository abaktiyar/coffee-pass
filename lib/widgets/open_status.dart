import 'package:material_ui/material_ui.dart';

import '../models/coffee_shop.dart';
import '../theme.dart';

/// ● Открыто до 22:00 / ● Закрыто до 08:00
class OpenStatus extends StatelessWidget {
  const OpenStatus({super.key, required this.shop, this.style});

  final CoffeeShop shop;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final isOpen = shop.isOpenAt(DateTime.now());
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: isOpen ? AppColors.open : AppColors.closed,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            isOpen
                ? 'Открыто до ${shop.closesAtLabel}'
                : 'Закрыто до ${shop.opensAtLabel}',
            style: (style ?? Theme.of(context).textTheme.bodySmall)?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
