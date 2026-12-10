import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

/// Reusable SAIC CAMPUS brand logo with rounded clipping, memory-optimized
/// image decoding, and a consistent fallback icon.
class SaicBrandLogo extends StatelessWidget {
  const SaicBrandLogo({
    super.key,
    this.size = 48,
    this.borderRadius = 14,
    this.fallbackColor = SaicPalette.sageDark,
    this.fallbackIconColor = Colors.white,
    this.fallbackIconSize,
  });

  static const String assetPath = 'assets/images/saic_app_logo.png';

  final double size;
  final double borderRadius;
  final Color fallbackColor;
  final Color fallbackIconColor;
  final double? fallbackIconSize;

  @override
  Widget build(BuildContext context) {
    final decodePx = (size * MediaQuery.devicePixelRatioOf(context)).round();
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        cacheWidth: decodePx > 0 ? decodePx : null,
        cacheHeight: decodePx > 0 ? decodePx : null,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: fallbackColor,
          alignment: Alignment.center,
          child: Icon(
            Icons.school_rounded,
            size: fallbackIconSize ?? (size * 0.55),
            color: fallbackIconColor,
          ),
        ),
      ),
    );
  }
}
