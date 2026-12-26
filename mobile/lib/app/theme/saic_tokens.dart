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
  static const brandGreen = Color(0xFF135D36);
  static const brandGreenDark = Color(0xFF0E4D2C);
  static const brandGreenSoft = Color(0xFFE3F5EB);
  static const brandOrange = Color(0xFFF28A27);
  static const charcoal = Color(0xFF15271D);
  static const neutralGray = Color(0xFF5A6D62);
  static const lightBorder = Color(0xFFE4ECE7);
  static const darkBlue = Color(0xFF67AFFF);
  static const darkAmber = Color(0xFFFFB74D);
  static const darkHeader = Color(0xFF142B45);
  static const darkVector = Color(0xFF3C76A7);
  static const darkGreenHeader = Color(0xFF0A2E1B);
  static const darkGreenVector = Color(0xFF1A5737);
  static const lightVector = Color(0xFF2D8656);

  // Legacy names remain aliases while screens migrate to semantic tokens.
  static const sage = brandGreen;
  static const sageDark = brandGreenDark;
  static const sageSoft = brandGreenSoft;
  static const yellow = brandOrange;
  static const brown = charcoal;
  static const mutedBrown = neutralGray;
  static const ivory = Color(0xFFF7FAF8);
  static const softBorder = lightBorder;
}

abstract final class SaicSurfaceColors {
  static const lightPage = Color(0xFFF7FAF8);
  static const lightContent = Color(0xFFFFFFFF);
  static const darkPage = Color(0xFF101318);
  static const darkContent = Color(0xFF1B212A);
  static const darkElevated = Color(0xFF252D38);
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
              : const Color(0xFFF0F3F1),
          border: isDark ? scheme.outlineVariant : SaicPalette.lightBorder,
          foreground: isDark ? scheme.onSurface : SaicPalette.neutralGray,
        );
      case SaicTone.info:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF172B43)
              : const Color(0xFFEAF2FF),
          border: isDark ? const Color(0xFF315F93) : const Color(0xFFBDD2F2),
          foreground: isDark
              ? const Color(0xFF9BC7FF)
              : const Color(0xFF1E4E8C),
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
