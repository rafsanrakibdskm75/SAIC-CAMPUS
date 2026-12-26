import 'package:material_ui/material_ui.dart';

/// Consistent spacing scale (4dp grid) for mobile and tablet layouts.
abstract final class SaicSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

/// Consistent corner radius scale.
abstract final class SaicRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 18;
  static const double xl = 22;
  static const double hero = 24;
  static const double pill = 999;
}

/// Short, purposeful timings and curves used by the mobile motion system.
abstract final class SaicMotion {
  static const Duration micro = Duration(milliseconds: 110);
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration standard = Duration(milliseconds: 240);
  static const Duration entrance = Duration(milliseconds: 320);
  static const Duration emphasized = Duration(milliseconds: 340);
  static const Duration cinematic = Duration(milliseconds: 520);
  static const Duration staggerStep = Duration(milliseconds: 45);

  static const Curve standardCurve = Curves.easeOutCubic;
  static const Curve emphasizedCurve = Curves.easeInOutCubicEmphasized;
  static const Curve tactileCurve = Curves.easeOutQuad;

  static bool isReduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration duration(BuildContext context, Duration base) =>
      isReduced(context) ? Duration.zero : base;
}

abstract final class SaicLayout {
  static const double dashboardHeader = 148;
  static const double compactHeader = 82;
  static const double pageMaxWidth = 1120;
  static const double navigationDockHeight = 68;
  static const double navigationDockGap = 4;
}

/// SAIC visual identity colors, kept here so every mobile module shares one palette.
abstract final class SaicPalette {
  // Primary Royal Navy & Warm Amber palette matching the redesigned SAIC CAMPUS UI.
  static const brandNavy = Color(0xFF102C57);
  static const brandNavyDark = Color(0xFF0C2348);
  static const brandNavyMid = Color(0xFF1B3F75);
  static const brandNavyWave = Color(0xFF2B5491);
  static const brandNavySoft = Color(0xFFE7EFFA);
  static const brandOrange = Color(0xFFF08B27);
  static const brandAmberLink = Color(0xFFF5A446);
  static const charcoal = Color(0xFF0E1F3D);
  static const neutralGray = Color(0xFF5A6B82);
  static const lightBorder = Color(0xFFE1E8F2);
  static const darkBlue = Color(0xFF67AFFF);
  static const darkAmber = Color(0xFFFFB74D);
  static const darkHeader = Color(0xFF0D203D);
  static const darkVector = Color(0xFF28528C);
  static const lightVector = Color(0xFF244C87);

  // Legacy aliases preserved so every module migrates seamlessly to the Navy palette.
  static const brandGreen = brandNavy;
  static const brandGreenDark = brandNavyDark;
  static const brandGreenSoft = brandNavySoft;
  static const darkGreenHeader = darkHeader;
  static const darkGreenVector = darkVector;
  static const sage = brandNavy;
  static const sageDark = brandNavyDark;
  static const sageSoft = brandNavySoft;
  static const yellow = brandOrange;
  static const brown = charcoal;
  static const mutedBrown = neutralGray;
  static const ivory = Color(0xFFF5F8FC);
  static const softBorder = lightBorder;
}

abstract final class SaicSurfaceColors {
  static const lightPage = Color(0xFFF5F8FC);
  static const lightContent = Color(0xFFFFFFFF);
  static const darkPage = Color(0xFF0D131D);
  static const darkContent = Color(0xFF161F2E);
  static const darkElevated = Color(0xFF1F2B3E);
}

abstract final class SaicFeedbackColors {
  static const passwordStrength = <Color>[
    Color(0xFFB3261E),
    Color(0xFFE36B22),
    Color(0xFFCC7A16),
    Color(0xFF5C8A45),
    Color(0xFF267541),
  ];
}

enum SaicTone { neutral, info, success, warning, danger }

@immutable
class SaicToneColors {
  const SaicToneColors({
    required this.background,
    required this.border,
    required this.foreground,
  });

  final Color background;
  final Color border;
  final Color foreground;
}

/// Semantic surface/foreground tokens supporting both light and dark themes.
abstract final class SaicSemanticColors {
  static SaicToneColors resolve(BuildContext context, SaicTone tone) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    switch (tone) {
      case SaicTone.neutral:
        return SaicToneColors(
          background: isDark
              ? scheme.surfaceContainerHigh
              : const Color(0xFFEEF3FA),
          border: isDark ? scheme.outlineVariant : SaicPalette.lightBorder,
          foreground: isDark ? scheme.onSurface : SaicPalette.neutralGray,
        );
      case SaicTone.info:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF172B43)
              : SaicPalette.brandNavySoft,
          border: isDark ? const Color(0xFF315F93) : const Color(0xFFC8D9F2),
          foreground: isDark
              ? const Color(0xFF9BC7FF)
              : SaicPalette.brandNavy,
        );
      case SaicTone.success:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF143021)
              : const Color(0xFFE7F4E9),
          border: isDark ? const Color(0xFF397A52) : const Color(0xFFB5DAB9),
          foreground: isDark
              ? const Color(0xFF8BD3A3)
              : const Color(0xFF246139),
        );
      case SaicTone.warning:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF3A2515)
              : const Color(0xFFFFF1E2),
          border: isDark ? const Color(0xFF9A5A24) : const Color(0xFFF2C18F),
          foreground: isDark
              ? const Color(0xFFFFBF7C)
              : const Color(0xFF894516),
        );
      case SaicTone.danger:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF3B1D22)
              : const Color(0xFFFDECEC),
          border: isDark ? const Color(0xFF8B3D48) : const Color(0xFFF0B8BE),
          foreground: isDark
              ? const Color(0xFFFFA0AA)
              : const Color(0xFF9F252D),
        );
    }
  }
}
