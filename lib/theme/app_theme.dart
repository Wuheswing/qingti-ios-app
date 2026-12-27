import 'package:flutter/material.dart';

class AppColors {
  // Light eye-care warm paper theme (matching user's reference screenshot)
  static const Color lightBackground = Color(0xFFF9F8F3);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBottomBar = Color(0xFFFCFBF7);
  static const Color primaryGreen = Color(0xFF1D6B52);
  static const Color primaryGreenLight = Color(0xFF2B8A6B);
  static const Color answerCardMint = Color(0xFFE3EFEA);
  static const Color answerCardBorder = Color(0xFFCDE2D9);
  static const Color textPrimary = Color(0xFF1D2129);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color textMuted = Color(0xFF9CA3AF);
  static const Color divider = Color(0xFFE8E6DF);
  static const Color errorCoral = Color(0xFFD94848);
  static const Color errorSoft = Color(0xFFFDECEC);
  static const Color warningAmber = Color(0xFFD9822B);
  static const Color warningSoft = Color(0xFFFFF4E5);

  // Dark night-study theme for iPhone & iPad OLED/Liquid Retina
  static const Color darkBackground = Color(0xFF131715);
  static const Color darkSurface = Color(0xFF1C221F);
  static const Color darkBottomBar = Color(0xFF181D1B);
  static const Color darkPrimaryGreen = Color(0xFF4CC39A);
  static const Color darkBadgeGreen = Color(0xFF247A5E);
  static const Color darkAnswerCard = Color(0xFF1D2D27);
  static const Color darkAnswerBorder = Color(0xFF2C453B);
  static const Color darkTextPrimary = Color(0xFFEDF2EF);
  static const Color darkTextSecondary = Color(0xFFA3B1AA);
  static const Color darkDivider = Color(0xFF2A332E);
}

class AppTheme {
  static const List<String> cjkFontFallback = [
    'PingFang SC',
    'Hiragino Sans GB',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
    'Noto Sans SC',
    'sans-serif',
  ];

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 768;

  static bool isWideTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 1024;

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primaryGreen,
      brightness: Brightness.light,
      primary: AppColors.primaryGreen,
      surface: AppColors.lightSurface,
      error: AppColors.errorCoral,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
      fontFamilyFallback: cjkFontFallback,
      dividerColor: AppColors.divider,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.lightBackground,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: AppColors.lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.divider),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.darkPrimaryGreen,
      brightness: Brightness.dark,
      primary: AppColors.darkPrimaryGreen,
      surface: AppColors.darkSurface,
      error: const Color(0xFFF07171),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.darkBackground,
      fontFamilyFallback: cjkFontFallback,
      dividerColor: AppColors.darkDivider,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.darkBackground,
        foregroundColor: AppColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: AppColors.darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.darkDivider),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
