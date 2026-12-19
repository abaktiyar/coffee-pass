import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const background = Color(0xFFF5F2EE);
  static const espresso = Color(0xFF2A1D15);
  static const espressoLight = Color(0xFF4B3527);
  static const caramel = Color(0xFFD39A5B);
  static const textPrimary = Color(0xFF1D1712);
  static const textSecondary = Color(0xFF8C8279);
  static const separator = Color(0x14000000);
  static const open = Color(0xFF34A853);
  static const closed = Color(0xFFD9483B);
  static const star = Color(0xFFF2A93B);
  static const userLocation = Color(0xFF0A84FF);
}

abstract final class AppShadows {
  static const card = [
    BoxShadow(color: Color(0x102A1D15), blurRadius: 20, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x0A2A1D15), blurRadius: 2, offset: Offset(0, 1)),
  ];
  static const raised = [
    BoxShadow(color: Color(0x2E2A1D15), blurRadius: 28, offset: Offset(0, 12)),
  ];
}

const cardDecoration = BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.all(Radius.circular(20)),
  boxShadow: AppShadows.card,
);

ThemeData buildAppTheme() {
  final base = ThemeData(
    colorScheme: const ColorScheme.light(
      primary: AppColors.espresso,
      secondary: AppColors.caramel,
      surface: Colors.white,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
      outline: Color(0xFFBDB3AA),
      error: AppColors.closed,
    ),
  );
  final text = base.textTheme;

  // Sizes and letter spacing follow Apple's SF Pro tracking table.
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: text
        .copyWith(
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
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: const CupertinoPageTransitionsBuilder(),
      },
    ),
    cupertinoOverrideTheme: CupertinoThemeData(
      primaryColor: AppColors.espresso,
      scaffoldBackgroundColor: AppColors.background,
      barBackgroundColor: AppColors.background.withValues(alpha: 0.85),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.espresso,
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
