import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'saic_tokens.dart';

abstract final class SaicTheme {
  static ThemeData light() {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: SaicPalette.sage,
          brightness: Brightness.light,
        ).copyWith(
          primary: SaicPalette.sageDark,
          onPrimary: Colors.white,
          primaryContainer: SaicPalette.sageSoft,
          onPrimaryContainer: SaicPalette.brown,
          secondary: SaicPalette.yellow,
          onSecondary: SaicPalette.brown,
          surface: SaicSurfaceColors.lightContent,
          onSurface: SaicPalette.brown,
          onSurfaceVariant: SaicPalette.mutedBrown,
          outline: const Color(0x33756B61),
          outlineVariant: SaicPalette.softBorder,
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: SaicSurfaceColors.lightPage,
      appBarTheme: const AppBarTheme(
        backgroundColor: SaicPalette.sageDark,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: SaicLayout.compactHeader,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: SaicSurfaceColors.lightContent,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shadowColor: SaicPalette.brown.withValues(alpha: .06),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
          side: const BorderSide(color: SaicPalette.softBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SaicSurfaceColors.lightContent,
        labelStyle: const TextStyle(color: SaicPalette.mutedBrown),
        hintStyle: const TextStyle(color: Color(0xFF9A9085)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(color: SaicPalette.softBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(color: SaicPalette.softBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(color: SaicPalette.sageDark, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: SaicSpacing.md,
          vertical: SaicSpacing.md,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SaicRadius.md),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: SaicPalette.sageDark,
          side: const BorderSide(color: SaicPalette.softBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SaicRadius.md),
          ),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        elevation: 0,
        backgroundColor: SaicSurfaceColors.lightContent,
        indicatorColor: SaicPalette.sageSoft,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.white.withValues(alpha: .82),
        indicatorColor: SaicPalette.sageSoft,
        selectedIconTheme: const IconThemeData(color: SaicPalette.sageDark),
        unselectedIconTheme: const IconThemeData(color: SaicPalette.mutedBrown),
        selectedLabelTextStyle: const TextStyle(
          color: SaicPalette.sageDark,
          fontWeight: FontWeight.w600,
        ),
      ),
      dividerColor: SaicPalette.softBorder,
    );
  }

  static ThemeData dark() {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: SaicPalette.sage,
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFFB2C982),
          onPrimary: const Color(0xFF263215),
          primaryContainer: const Color(0xFF384527),
          onPrimaryContainer: const Color(0xFFE3EDC9),
          secondary: SaicPalette.yellow,
          onSecondary: SaicPalette.brown,
          surface: SaicSurfaceColors.darkContent,
          onSurface: const Color(0xFFF7F2E8),
          onSurfaceVariant: const Color(0xFFC4B9AA),
          outlineVariant: const Color(0xFF51483E),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: SaicSurfaceColors.darkPage,
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF35452A),
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: SaicLayout.compactHeader,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: SaicSpacing.md,
          vertical: SaicSpacing.md,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SaicRadius.md),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        backgroundColor: SaicSurfaceColors.darkPage,
        indicatorColor: colorScheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colorScheme.surface,
        indicatorColor: colorScheme.primaryContainer,
      ),
      dividerColor: colorScheme.outlineVariant,
    );
  }
}
