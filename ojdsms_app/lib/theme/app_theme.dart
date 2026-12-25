import 'package:flutter/material.dart';

/// Shared calm Deep-Ocean & Midnight-Slate palette synced with client/src/index.css.
class AppColors {
  // Light Mode (warm stone canvas + alabaster white cards + deep ocean sidebar)
  static const lightBg = Color(0xFFE5E1D8);
  static const lightCard = Color(0xFFFAF9F6);
  static const lightRaised = Color(0xFFDFDAD0);
  static const lightThBg = Color(0xFFEBE8E0);
  static const lightBorder = Color(0xFFD3CEC2);
  static const lightText = Color(0xFF111827);
  static const lightTextSecondary = Color(0xFF374151);
  static const lightMuted = Color(0xFF5B6678);
  static const lightPrimary = Color(0xFF0F6B9B);
  static const lightSidebarTop = Color(0xFF0B3558);
  static const lightSidebarMid = Color(0xFF0E416B);
  static const lightSidebarBot = Color(0xFF114C7B);
  static const lightHeroStart = Color(0xFF0D436E);
  static const lightHeroMid = Color(0xFF125687);
  static const lightHeroEnd = Color(0xFF1A689C);

  // Dark Mode (midnight slate canvas + layered navy cards + calm sky-teal accent)
  static const darkBg = Color(0xFF0A111A);
  static const darkCard = Color(0xFF111B28);
  static const darkRaised = Color(0xFF172334);
  static const darkThBg = Color(0xFF131F2F);
  static const darkBorder = Color(0xFF203044);
  static const darkText = Color(0xFFEDF2F7);
  static const darkTextSecondary = Color(0xFFC5D1DF);
  static const darkMuted = Color(0xFF8496AD);
  static const darkPrimary = Color(0xFF38A3C7);
  static const darkSidebarTop = Color(0xFF081C30);
  static const darkSidebarMid = Color(0xFF0B253E);
  static const darkSidebarBot = Color(0xFF0E2E4C);
  static const darkHeroStart = Color(0xFF0C3352);
  static const darkHeroMid = Color(0xFF10446B);
  static const darkHeroEnd = Color(0xFF165682);

  // Semantic
  static const success = Color(0xFF15803D);
  static const successSolid = Color(0xFF166534);
  static const successSoft = Color(0xFFDCFCE7);
  static const successDark = Color(0xFF6EE7B7);
  static const warning = Color(0xFF92400E);
  static const warningSoft = Color(0xFFFEF3C7);
  static const warningDark = Color(0xFFFCD34D);
  static const danger = Color(0xFFBE123C);
  static const dangerSoft = Color(0xFFFFE4E6);
  static const dangerDark = Color(0xFFFDA4AF);
}

class AppTheme {
  /// Refined executive dual-font pairing:
  /// - [displayFont] (`SpaceGrotesk`): sharp architectural headings, brand titles & hero KPIs.
  /// - [fontFamily] (`Manrope`): ultra-legible, refined UI body, forms, tables & navigation.
  static const String fontFamily = 'Manrope';
  static const String displayFont = 'SpaceGrotesk';

  static TextTheme _buildTextTheme(Color primaryText, Color secondaryText, Color mutedText) {
    return TextTheme(
      displayLarge: TextStyle(fontFamily: displayFont, fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -1.1, height: 1.12, color: primaryText),
      displayMedium: TextStyle(fontFamily: displayFont, fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -0.8, height: 1.18, color: primaryText),
      headlineMedium: TextStyle(fontFamily: displayFont, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.55, height: 1.24, color: primaryText),
      headlineSmall: TextStyle(fontFamily: displayFont, fontSize: 18.5, fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.26, color: primaryText),
      titleLarge: TextStyle(fontFamily: displayFont, fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.28, color: primaryText),
      titleMedium: TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.15, height: 1.32, color: primaryText),
      titleSmall: TextStyle(fontFamily: fontFamily, fontSize: 13.5, fontWeight: FontWeight.w600, letterSpacing: -0.05, height: 1.35, color: primaryText),
      bodyLarge: TextStyle(fontFamily: fontFamily, fontSize: 14.5, fontWeight: FontWeight.w500, letterSpacing: -0.05, height: 1.46, color: primaryText),
      bodyMedium: TextStyle(fontFamily: fontFamily, fontSize: 13.5, fontWeight: FontWeight.w500, height: 1.44, color: secondaryText),
      bodySmall: TextStyle(fontFamily: fontFamily, fontSize: 12, fontWeight: FontWeight.w500, height: 1.38, color: mutedText),
      labelLarge: TextStyle(fontFamily: fontFamily, fontSize: 13.5, fontWeight: FontWeight.w700, letterSpacing: 0.1, color: primaryText),
      labelMedium: TextStyle(fontFamily: fontFamily, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.15, color: secondaryText),
      labelSmall: TextStyle(fontFamily: fontFamily, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.55, color: mutedText),
    );
  }

  static ThemeData light() {
    final textTheme = _buildTextTheme(AppColors.lightText, AppColors.lightTextSecondary, AppColors.lightMuted);
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      textTheme: textTheme,
      colorScheme: const ColorScheme.light(
        primary: AppColors.lightPrimary,
        secondary: AppColors.lightHeroMid,
        surface: AppColors.lightCard,
        error: AppColors.danger,
        onPrimary: Colors.white,
        onSurface: AppColors.lightText,
      ),
      scaffoldBackgroundColor: AppColors.lightBg,
      dividerColor: AppColors.lightBorder,
    );
    return base.copyWith(
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: ZoomPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: ZoomPageTransitionsBuilder(),
        },
      ),
      splashFactory: InkRipple.splashFactory,
      cardTheme: CardThemeData(
        color: AppColors.lightCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.lightBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFFCFBF9),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: Color(0xFFC4BDB0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: Color(0xFFC4BDB0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.lightPrimary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.3),
        ),
        hintStyle: const TextStyle(fontFamily: fontFamily, color: AppColors.lightMuted, fontSize: 13.5, fontWeight: FontWeight.w400),
        labelStyle: const TextStyle(fontFamily: fontFamily, color: AppColors.lightTextSecondary, fontSize: 13, fontWeight: FontWeight.w500),
        floatingLabelStyle: const TextStyle(fontFamily: fontFamily, color: AppColors.lightPrimary, fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.lightPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 0.05),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.lightText,
          side: const BorderSide(color: Color(0xFFC4BDB0)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.lightPrimary,
          textStyle: const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: const Color(0xFFEFEDE7),
        selectedColor: AppColors.lightPrimary.withValues(alpha: 0.16),
        disabledColor: const Color(0xFFE5E1D8),
        labelStyle: const TextStyle(fontFamily: fontFamily, fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.lightText),
        secondaryLabelStyle: const TextStyle(fontFamily: fontFamily, fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.lightPrimary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: const BorderSide(color: AppColors.lightBorder),
        checkmarkColor: AppColors.lightPrimary,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.lightPrimary,
        unselectedLabelColor: AppColors.lightMuted,
        indicatorColor: AppColors.lightPrimary,
        dividerColor: AppColors.lightBorder,
        labelStyle: TextStyle(fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.lightSidebarTop,
        contentTextStyle: const TextStyle(fontFamily: fontFamily, color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 6,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.lightCard,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(fontFamily: displayFont, fontSize: 18.5, fontWeight: FontWeight.w700, letterSpacing: -0.35, color: AppColors.lightText),
        contentTextStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13.5, color: AppColors.lightTextSecondary, height: 1.45),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: AppColors.lightBorder)),
      ),
    );
  }

  static ThemeData dark() {
    final textTheme = _buildTextTheme(AppColors.darkText, AppColors.darkTextSecondary, AppColors.darkMuted);
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      textTheme: textTheme,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.darkPrimary,
        secondary: AppColors.darkHeroEnd,
        surface: AppColors.darkCard,
        error: AppColors.dangerDark,
        onPrimary: Color(0xFF061826),
        onSurface: AppColors.darkText,
      ),
      scaffoldBackgroundColor: AppColors.darkBg,
      dividerColor: AppColors.darkBorder,
    );
    return base.copyWith(
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: ZoomPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: ZoomPageTransitionsBuilder(),
        },
      ),
      splashFactory: InkRipple.splashFactory,
      cardTheme: CardThemeData(
        color: AppColors.darkCard,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.darkBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF0C1521),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: Color(0xFF283C55)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: Color(0xFF283C55)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.darkPrimary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.dangerDark, width: 1.3),
        ),
        hintStyle: const TextStyle(fontFamily: fontFamily, color: AppColors.darkMuted, fontSize: 13.5, fontWeight: FontWeight.w400),
        labelStyle: const TextStyle(fontFamily: fontFamily, color: AppColors.darkTextSecondary, fontSize: 13, fontWeight: FontWeight.w500),
        floatingLabelStyle: const TextStyle(fontFamily: fontFamily, color: AppColors.darkPrimary, fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.darkPrimary,
          foregroundColor: const Color(0xFF061826),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 0.05),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.darkText,
          side: const BorderSide(color: Color(0xFF2A3E57)),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          textStyle: const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.darkPrimary,
          textStyle: const TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.darkRaised,
        selectedColor: AppColors.darkPrimary.withValues(alpha: 0.24),
        disabledColor: const Color(0xFF131D2B),
        labelStyle: const TextStyle(fontFamily: fontFamily, fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.darkTextSecondary),
        secondaryLabelStyle: const TextStyle(fontFamily: fontFamily, fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.darkPrimary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: const BorderSide(color: Color(0xFF2B3F59)),
        checkmarkColor: AppColors.darkPrimary,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.darkPrimary,
        unselectedLabelColor: AppColors.darkMuted,
        indicatorColor: AppColors.darkPrimary,
        dividerColor: AppColors.darkBorder,
        labelStyle: TextStyle(fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w700),
        unselectedLabelStyle: TextStyle(fontFamily: fontFamily, fontSize: 13, fontWeight: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.darkRaised,
        contentTextStyle: const TextStyle(fontFamily: fontFamily, color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 6,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.darkCard,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(fontFamily: displayFont, fontSize: 18.5, fontWeight: FontWeight.w700, letterSpacing: -0.35, color: AppColors.darkText),
        contentTextStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13.5, color: AppColors.darkTextSecondary, height: 1.45),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: AppColors.darkBorder)),
      ),
    );
  }
}
