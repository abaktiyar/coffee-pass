import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'pressable.dart';

/// Full-width button: espresso for the main action, white for secondary ones.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.isSecondary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool isSecondary;

  @override
  Widget build(BuildContext context) {
    final foreground = isSecondary ? AppColors.espresso : Colors.white;
    return Pressable(
      onTap: isLoading ? null : onPressed,
      child: AnimatedOpacity(
        opacity: onPressed == null ? 0.4 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          height: 54,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSecondary ? Colors.white : null,
            gradient: isSecondary
                ? null
                : const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.espressoLight, AppColors.espresso],
                  ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: isSecondary ? AppShadows.card : AppShadows.raised,
          ),
          child: isLoading
              ? CupertinoActivityIndicator(color: foreground)
              : Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: foreground),
                ),
        ),
      ),
    );
  }
}
