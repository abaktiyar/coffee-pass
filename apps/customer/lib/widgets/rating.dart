import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// ★ 4,8
class Rating extends StatelessWidget {
  const Rating({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.star_rounded, size: 17, color: AppColors.star),
        const SizedBox(width: 2),
        Text(
          value.toStringAsFixed(1).replaceAll('.', ','),
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ],
    );
  }
}
