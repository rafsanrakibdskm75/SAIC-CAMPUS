import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'saic_tokens.dart';

abstract final class SaicTheme {
  static ThemeData light() {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: SaicPalette.brandNavy,
          brightness: Brightness.light,
        ).copyWith(
          primary: SaicPalette.brandNavy,
          onPrimary: Colors.white,
          primaryContainer: SaicPalette.brandNavySoft,
          onPrimaryContainer: SaicPalette.brandNavyDark,
          secondary: SaicPalette.brandOrange,
          onSecondary: SaicPalette.charcoal,
          tertiary: SaicPalette.brandNavyWave,
          onTertiary: Colors.white,
          surface: SaicSurfaceColors.lightContent,
          onSurface: SaicPalette.charcoal,
          onSurfaceVariant: SaicPalette.neutralGray,
          outline: const Color(0xFF8A99AE),
          outlineVariant: SaicPalette.lightBorder,
          error: const Color(0xFFB3261E),
          onError: Colors.white,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: SaicSurfaceColors.lightPage,
      appBarTheme: const AppBarTheme(
        backgroundColor: SaicPalette.brandGreenDark,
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
        elevation: 2,
        shadowColor: SaicPalette.charcoal.withValues(alpha: .06),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
          side: const BorderSide(color: SaicPalette.lightBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: SaicSurfaceColors.lightContent,
        labelStyle: const TextStyle(color: SaicPalette.neutralGray),
        hintStyle: const TextStyle(color: Color(0xFF68736C)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(color: SaicPalette.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(color: SaicPalette.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(
            color: SaicPalette.brandGreen,
            width: 1.5,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(color: Color(0xFFB3261E)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: const BorderSide(color: Color(0xFFB3261E), width: 1.5),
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
          foregroundColor: SaicPalette.brandGreenDark,
          side: const BorderSide(color: SaicPalette.lightBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SaicRadius.md),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        backgroundColor: SaicSurfaceColors.lightContent,
        indicatorColor: SaicPalette.brandGreenDark,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: Colors.white, size: 22);
          }
          return const IconThemeData(color: SaicPalette.charcoal, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: SaicPalette.brandGreenDark,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            );
          }
          return const TextStyle(
            color: SaicPalette.charcoal,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          );
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: SaicSurfaceColors.lightPage,
        indicatorColor: SaicPalette.brandGreenDark,
        indicatorShape: StadiumBorder(),
        selectedIconTheme: IconThemeData(color: Colors.white),
        unselectedIconTheme: IconThemeData(color: SaicPalette.neutralGray),
        selectedLabelTextStyle: TextStyle(
          color: SaicPalette.brandGreenDark,
          fontWeight: FontWeight.w700,
        ),
      ),
      dividerColor: SaicPalette.lightBorder,
      dialogTheme: DialogThemeData(
        backgroundColor: SaicSurfaceColors.lightContent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: SaicSurfaceColors.lightContent,
        modalBackgroundColor: SaicSurfaceColors.lightContent,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: SaicPalette.charcoal,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.sm),
        ),
      ),
    );
  }

  static ThemeData dark() {
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: SaicPalette.sage,
          brightness: Brightness.dark,
        ).copyWith(
          primary: SaicPalette.darkBlue,
          onPrimary: const Color(0xFF071523),
          primaryContainer: const Color(0xFF183956),
          onPrimaryContainer: const Color(0xFFD6E8FF),
          secondary: SaicPalette.darkAmber,
          onSecondary: const Color(0xFF2B1900),
          tertiary: const Color(0xFF9CC6FF),
          onTertiary: const Color(0xFF102B49),
          surface: SaicSurfaceColors.darkContent,
          onSurface: const Color(0xFFF3F6FA),
          onSurfaceVariant: const Color(0xFFB5BFCC),
          outline: const Color(0xFF7D8998),
          outlineVariant: const Color(0xFF3C4653),
          error: const Color(0xFFFFB4AB),
          onError: const Color(0xFF690005),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: SaicSurfaceColors.darkPage,
      appBarTheme: const AppBarTheme(
        backgroundColor: SaicPalette.darkHeader,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: SaicLayout.compactHeader,
        shape: RoundedRectangleBorder(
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
        labelStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        hintStyle: TextStyle(color: colorScheme.onSurfaceVariant),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SaicRadius.md),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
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
          foregroundColor: colorScheme.primary,
          side: BorderSide(color: colorScheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SaicRadius.md),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        backgroundColor: SaicSurfaceColors.darkPage,
        indicatorColor: colorScheme.primary,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colorScheme.onPrimary, size: 22);
          }
          return IconThemeData(color: colorScheme.onSurfaceVariant, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              color: colorScheme.primary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            );
          }
          return TextStyle(
            color: colorScheme.onSurfaceVariant,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colorScheme.surface,
        indicatorColor: colorScheme.primary,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(color: colorScheme.onPrimary),
        unselectedIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
      ),
      dividerColor: colorScheme.outlineVariant,
      dialogTheme: DialogThemeData(
        backgroundColor: SaicSurfaceColors.darkElevated,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: TextStyle(
          color: colorScheme.onSurfaceVariant,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.lg),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorScheme.surface,
        modalBackgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: SaicSurfaceColors.darkElevated,
        contentTextStyle: TextStyle(color: colorScheme.onSurface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SaicRadius.sm),
        ),
      ),
    );
  }
}
