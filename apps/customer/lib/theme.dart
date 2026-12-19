import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Colors that are the same in light and dark mode. Everything else comes
/// from the theme's [ColorScheme].
abstract final class AppColors {
  static const espresso = Color(0xFF2A1D15);
  static const espressoLight = Color(0xFF4B3527);
  static const caramel = Color(0xFFD39A5B);
  static const open = Color(0xFF34C759);
  static const closed = Color(0xFFFF453A);
  static const star = Color(0xFFFF9F0A);
  static const userLocation = Color(0xFF0A84FF);
}

abstract final class AppShadows {
  static const card = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 16, offset: Offset(0, 4)),
  ];
  static const raised = [
    BoxShadow(color: Color(0x26000000), blurRadius: 24, offset: Offset(0, 10)),
  ];
}

BoxDecoration cardDecoration(BuildContext context) => BoxDecoration(
  color: Theme.of(context).colorScheme.surface,
  borderRadius: const BorderRadius.all(Radius.circular(20)),
  boxShadow: AppShadows.card,
);

/// iOS system colors: grouped grey background with white cards in light mode,
/// black background with dark grey cards in dark mode.
ThemeData buildAppTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final background = isDark ? Colors.black : const Color(0xFFF2F2F7);
  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: isDark ? Colors.white : const Color(0xFF111111),
    onPrimary: isDark ? Colors.black : Colors.white,
    secondary: isDark ? const Color(0xFFC8A27A) : const Color(0xFF6F4E37),
    onSecondary: isDark ? Colors.black : Colors.white,
    surface: isDark ? const Color(0xFF1C1C1E) : Colors.white,
    onSurface: isDark ? Colors.white : Colors.black,
    onSurfaceVariant: isDark
        ? const Color(0xFF98989F)
        : const Color(0xFF8A8A8E),
    outlineVariant: isDark ? const Color(0xFF38383A) : const Color(0xFFE5E5EA),
    error: AppColors.closed,
    onError: Colors.white,
  );
  final base = ThemeData(colorScheme: colorScheme);
  final text = base.textTheme;

  // Sizes and letter spacing follow Apple's SF Pro tracking table.
  return base.copyWith(
    scaffoldBackgroundColor: background,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dividerColor: colorScheme.outlineVariant,
    textTheme: text
        .copyWith(
          headlineMedium: text.headlineMedium?.copyWith(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.36,
          ),
          headlineSmall: text.headlineSmall?.copyWith(
            fontSize: 34,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.37,
            height: 1.1,
          ),
          titleLarge: text.titleLarge?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.38,
          ),
          titleMedium: text.titleMedium?.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.43,
          ),
          bodyLarge: text.bodyLarge?.copyWith(
            fontSize: 17,
            letterSpacing: -0.43,
            height: 1.35,
          ),
          bodyMedium: text.bodyMedium?.copyWith(
            fontSize: 15,
            letterSpacing: -0.23,
          ),
          bodySmall: text.bodySmall?.copyWith(
            fontSize: 13,
            letterSpacing: -0.08,
          ),
          labelLarge: text.labelLarge?.copyWith(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.43,
          ),
          labelMedium: text.labelMedium?.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.08,
          ),
          labelSmall: text.labelSmall?.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        )
        .apply(
          bodyColor: colorScheme.onSurface,
          displayColor: colorScheme.onSurface,
        ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const CupertinoPageTransitionsBuilder(),
      },
    ),
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: brightness,
      primaryColor: colorScheme.primary,
      scaffoldBackgroundColor: background,
      barBackgroundColor: background.withValues(alpha: 0.85),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark
          ? const Color(0xFF2C2C2E)
          : const Color(0xFF1C1C1E),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentTextStyle: text.bodyMedium?.copyWith(
        color: Colors.white,
        fontSize: 15,
        letterSpacing: -0.23,
      ),
    ),
  );
}
