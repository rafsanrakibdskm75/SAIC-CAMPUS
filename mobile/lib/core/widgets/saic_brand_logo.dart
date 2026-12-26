import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

/// Reusable SAIC CAMPUS brand logo with rounded clipping, memory-optimized
/// image decoding, and a consistent fallback icon.
class SaicBrandLogo extends StatelessWidget {
  const SaicBrandLogo({
    super.key,
    this.size = 48,
    this.borderRadius = 14,
    this.fallbackColor = SaicPalette.brandNavyDark,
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

/// Crisp vector shield + graduation cap + open book emblem matching the
/// redesigned SAIC CAMPUS login & splash presentation.
class SaicCampusEmblem extends StatelessWidget {
  const SaicCampusEmblem({super.key, this.size = 104});

  final double size;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _SaicCampusEmblemPainter()),
      ),
    );
  }
}

class _SaicCampusEmblemPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    // 1. Deep navy shield outline
    final shieldPath = Path()
      ..moveTo(cx, h * 0.08)
      ..lineTo(w * 0.84, h * 0.22)
      ..lineTo(w * 0.84, h * 0.57)
      ..quadraticBezierTo(w * 0.84, h * 0.82, cx, h * 0.93)
      ..quadraticBezierTo(w * 0.16, h * 0.82, w * 0.16, h * 0.57)
      ..lineTo(w * 0.16, h * 0.22)
      ..close();

    final shieldFill = Paint()..color = Colors.white;
    final shieldStroke = Paint()
      ..color = SaicPalette.brandNavyDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.068
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(shieldPath, shieldFill);
    canvas.drawPath(shieldPath, shieldStroke);

    // 2. Graduation cap (sky-blue & navy)
    final capTop = Path()
      ..moveTo(cx, h * 0.22)
      ..lineTo(w * 0.72, h * 0.34)
      ..lineTo(cx, h * 0.46)
      ..lineTo(w * 0.28, h * 0.34)
      ..close();

    final capPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF1F78C8), Color(0xFF12468A)],
      ).createShader(Rect.fromLTWH(w * 0.25, h * 0.20, w * 0.5, h * 0.32));
    canvas.drawPath(capTop, capPaint);

    // Cap base crown
    final capBase = Path()
      ..moveTo(w * 0.36, h * 0.39)
      ..lineTo(w * 0.36, h * 0.51)
      ..quadraticBezierTo(cx, h * 0.57, w * 0.64, h * 0.51)
      ..lineTo(w * 0.64, h * 0.39)
      ..close();
    canvas.drawPath(capBase, Paint()..color = const Color(0xFF12468A));

    // Tassel on left
    final tasselPaint = Paint()
      ..color = const Color(0xFF1B5DA8)
      ..strokeWidth = w * 0.024
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.31, h * 0.35),
      Offset(w * 0.31, h * 0.49),
      tasselPaint,
    );
    canvas.drawCircle(
      Offset(w * 0.31, h * 0.50),
      w * 0.022,
      Paint()..color = SaicPalette.brandOrange,
    );

    // 3. Open book pages (warm amber/orange sweeping wings)
    final leftPage = Path()
      ..moveTo(cx - w * 0.015, h * 0.68)
      ..quadraticBezierTo(w * 0.35, h * 0.56, w * 0.14, h * 0.61)
      ..lineTo(w * 0.10, h * 0.72)
      ..quadraticBezierTo(w * 0.32, h * 0.69, cx - w * 0.015, h * 0.80)
      ..close();

    final rightPage = Path()
      ..moveTo(cx + w * 0.015, h * 0.68)
      ..quadraticBezierTo(w * 0.65, h * 0.56, w * 0.86, h * 0.61)
      ..lineTo(w * 0.90, h * 0.72)
      ..quadraticBezierTo(w * 0.68, h * 0.69, cx + w * 0.015, h * 0.80)
      ..close();

    final bookPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF6A832), Color(0xFFDF6C1B)],
      ).createShader(Rect.fromLTWH(w * 0.08, h * 0.56, w * 0.84, h * 0.26));

    canvas.drawPath(leftPage, bookPaint);
    canvas.drawPath(rightPage, bookPaint);

    // Highlight inner white page lines
    final pageLine = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.02
      ..strokeCap = StrokeCap.round;

    final leftCurve = Path()
      ..moveTo(cx - w * 0.04, h * 0.73)
      ..quadraticBezierTo(w * 0.33, h * 0.63, w * 0.18, h * 0.66);
    final rightCurve = Path()
      ..moveTo(cx + w * 0.04, h * 0.73)
      ..quadraticBezierTo(w * 0.67, h * 0.63, w * 0.82, h * 0.66);
    canvas.drawPath(leftCurve, pageLine);
    canvas.drawPath(rightCurve, pageLine);

    // 4. Outward directional arrows on left & right of book
    final arrowPaint = Paint()..color = const Color(0xFFE57822);
    // Left arrow tip
    final leftArrow = Path()
      ..moveTo(w * 0.02, h * 0.64)
      ..lineTo(w * 0.14, h * 0.58)
      ..lineTo(w * 0.12, h * 0.68)
      ..close();
    canvas.drawPath(leftArrow, arrowPaint);
    // Right arrow tip
    final rightArrow = Path()
      ..moveTo(w * 0.98, h * 0.64)
      ..lineTo(w * 0.86, h * 0.58)
      ..lineTo(w * 0.88, h * 0.68)
      ..close();
    canvas.drawPath(rightArrow, arrowPaint);

    // Keep math import used if needed for subtle dot symmetry
    final dotR = math.max(1.0, w * 0.015);
    canvas.drawCircle(Offset(cx, h * 0.86), dotR, Paint()..color = SaicPalette.brandNavyDark);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
