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
  static const double lg = 16;
  static const double pill = 999;
}

/// Short, purposeful timings used by the mobile motion system.
abstract final class SaicMotion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration standard = Duration(milliseconds: 220);
  static const Duration entrance = Duration(milliseconds: 320);
}

abstract final class SaicLayout {
  static const double dashboardHeader = 148;
  static const double compactHeader = 82;
  static const double pageMaxWidth = 1120;
  static const double navigationDockHeight = 66;
}

/// SAIC visual identity colors, kept here so every mobile module shares one palette.
abstract final class SaicPalette {
  static const sage = Color(0xFF8D9F5E);
  static const sageDark = Color(0xFF65783D);
  static const sageSoft = Color(0xFFE8EDDC);
  static const yellow = Color(0xFFFEC868);
  static const brown = Color(0xFF473C33);
  static const mutedBrown = Color(0xFF756B61);
  static const ivory = Color(0xFFFBF8ED);
  static const softBorder = Color(0x1A473C33);
}

abstract final class SaicSurfaceColors {
  static const lightPage = Color(0xFFF2F3EC);
  static const lightContent = Color(0xFFFFFFFF);
  static const darkPage = Color(0xFF171A16);
  static const darkContent = Color(0xFF222720);
  static const darkElevated = Color(0xFF2A3028);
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
              : SaicPalette.sageSoft,
          border: isDark ? scheme.outlineVariant : SaicPalette.softBorder,
          foreground: isDark ? scheme.onSurface : SaicPalette.brown,
        );
      case SaicTone.info:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF0F2942)
              : const Color(0xFFEFF6FF),
          border: isDark ? const Color(0xFF1D4ED8) : const Color(0xFFBFDBFE),
          foreground: isDark
              ? const Color(0xFF93C5FD)
              : const Color(0xFF1E40AF),
        );
      case SaicTone.success:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF052E1C)
              : const Color(0xFFECFDF5),
          border: isDark ? const Color(0xFF047857) : const Color(0xFFA7F3D0),
          foreground: isDark
              ? const Color(0xFF6EE7B7)
              : const Color(0xFF065F46),
        );
      case SaicTone.warning:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF3A2305)
              : const Color(0xFFFFFBEB),
          border: isDark ? const Color(0xFFB45309) : const Color(0xFFFDE68A),
          foreground: isDark
              ? const Color(0xFFFCD34D)
              : const Color(0xFF92400E),
        );
      case SaicTone.danger:
        return SaicToneColors(
          background: isDark
              ? const Color(0xFF3E1015)
              : const Color(0xFFFEF2F2),
          border: isDark ? const Color(0xFFB91C1C) : const Color(0xFFFECACA),
          foreground: isDark
              ? const Color(0xFFFCA5A5)
              : const Color(0xFF991B1B),
        );
    }
  }
}
