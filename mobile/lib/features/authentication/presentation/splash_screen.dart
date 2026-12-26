import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_vector_scene.dart';
import '../../../core/widgets/saic_brand_logo.dart';

/// Animated motion-graphics splash screen showcasing the SAIC Institute of
/// Management & Technology campus building with Ken Burns camera motion,
/// architectural framing overlays, glass-facade light sweep, and staggered
/// brand typography.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  static const String buildingAssetPath =
      'assets/images/saic_campus_building.jpg';

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  // Choreographed motion-graphics timelines (all settle cleanly at t = 1.0).
  late final Animation<double> _photoFade;
  late final Animation<double> _kenBurnsScale;
  late final Animation<double> _kenBurnsOffsetY;
  late final Animation<double> _graphicsReveal;
  late final Animation<double> _lightSweep;
  late final Animation<double> _emblemScale;
  late final Animation<double> _emblemFade;
  late final Animation<double> _titleReveal;
  late final Animation<double> _subtitleReveal;
  late final Animation<double> _pillReveal;
  late final Animation<double> _progressFill;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _photoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.30, curve: Curves.easeOut),
    );
    _kenBurnsScale = Tween<double>(begin: 1.14, end: 1.02).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    _kenBurnsOffsetY = Tween<double>(begin: 18.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.92, curve: Curves.easeOutCubic),
      ),
    );
    _graphicsReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.06, 0.52, curve: Curves.easeOutCubic),
    );
    _lightSweep = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.78, curve: Curves.easeInOutCubic),
    );
    _emblemScale = Tween<double>(begin: 0.76, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.16, 0.56, curve: Curves.easeOutBack),
      ),
    );
    _emblemFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.16, 0.44, curve: Curves.easeOut),
    );
    _titleReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.30, 0.68, curve: Curves.easeOutCubic),
    );
    _subtitleReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.42, 0.76, curve: Curves.easeOutCubic),
    );
    _pillReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.52, 0.84, curve: Curves.easeOutCubic),
    );
    _progressFill = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 1.0, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (SaicMotion.isReduced(context)) {
      _controller.value = 1.0;
    } else if (!_controller.isAnimating && _controller.value == 0.0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isCompact = screenHeight < 680;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: SaicPalette.brandNavyDark,
        body: SaicVectorCanopy(
          pose: SaicVectorPose.splash,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final titleT = _titleReveal.value;
              final subT = _subtitleReveal.value;
              final pillT = _pillReveal.value;
              final letterSpacing = lerpDouble(5.4, 2.2, titleT) ?? 2.2;

              return Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Exact SAIC campus building photo with smooth Ken Burns push
                  FadeTransition(
                    opacity: _photoFade,
                    child: ClipRect(
                      child: Transform.translate(
                        offset: Offset(0, _kenBurnsOffsetY.value),
                        child: Transform.scale(
                          scale: _kenBurnsScale.value,
                          alignment: const Alignment(0, -0.15),
                          child: Image.asset(
                            SplashScreen.buildingAssetPath,
                            fit: BoxFit.cover,
                            alignment: const Alignment(0, -0.18),
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 2. Atmospheric vignette keeping the building clear in center
                  //    while giving high contrast for top emblem & bottom brand.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.24, 0.56, 0.80, 1.0],
                        colors: [
                          SaicPalette.brandNavyDark.withValues(alpha: 0.52),
                          SaicPalette.brandNavyDark.withValues(alpha: 0.08),
                          Colors.transparent,
                          SaicPalette.brandNavyDark.withValues(alpha: 0.76),
                          SaicPalette.brandNavyDark.withValues(alpha: 0.96),
                        ],
                      ),
                    ),
                  ),

                  // 3. Motion-graphics architectural framing, diagonal light
                  //    sweep across the glass facade, scanline & kinetic arcs.
                  IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _SplashMotionGraphicsPainter(
                          reveal: _graphicsReveal.value,
                          sweep: _lightSweep.value,
                          progress: _controller.value,
                          accentColor: isDark
                              ? SaicPalette.darkBlue
                              : SaicPalette.brandOrange,
                        ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),

                  // 4. Staggered brand emblem & bottom kinetic typography
                  SafeArea(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: isCompact ? 16 : 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(height: isCompact ? 6 : 16),
                          // Floating emblem with kinetic pulse ring in sky area
                          FadeTransition(
                            opacity: _emblemFade,
                            child: ScaleTransition(
                              scale: _emblemScale,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    width: isCompact ? 82 : 96,
                                    height: isCompact ? 82 : 96,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(26),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.34,
                                        ),
                                        width: 1.5,
                                      ),
                                      color: SaicPalette.brandNavyDark
                                          .withValues(alpha: 0.26),
                                    ),
                                  ),
                                  Container(
                                    width: isCompact ? 68 : 80,
                                    height: isCompact ? 68 : 80,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: [
                                        BoxShadow(
                                          color: SaicPalette.brandNavyDark
                                              .withValues(alpha: 0.42),
                                          blurRadius: 24,
                                          offset: const Offset(0, 10),
                                        ),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: SaicCampusEmblem(
                                      size: isCompact ? 56 : 66,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const Spacer(),

                          // Bottom motion-graphics title block
                          Transform.translate(
                            offset: Offset(0, 18 * (1 - titleT)),
                            child: Opacity(
                              opacity: titleT,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Expanding amber accent bar
                                  Container(
                                    width: lerpDouble(12, 44, titleT),
                                    height: 3.5,
                                    decoration: BoxDecoration(
                                      color: SaicPalette.brandOrange,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'SAIC CAMPUS',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: isCompact ? 24 : 28,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: letterSpacing,
                                      shadows: [
                                        Shadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.45,
                                          ),
                                          blurRadius: 14,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Transform.translate(
                            offset: Offset(0, 14 * (1 - subT)),
                            child: Opacity(
                              opacity: subT,
                              child: const Text(
                                'Saic Institute of Management & Technology\nMirpur-14, Dhaka',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  height: 1.45,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Transform.translate(
                            offset: Offset(0, 12 * (1 - pillT)),
                            child: Opacity(
                              opacity: pillT,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(
                                    SaicRadius.pill,
                                  ),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.24),
                                  ),
                                ),
                                child: const Text(
                                  'Learn • Manage • Grow',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: isCompact ? 14 : 22),

                          // Kinetic progress line
                          SizedBox(
                            width: 112,
                            height: 4,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: Stack(
                                children: [
                                  ColoredBox(
                                    color: Colors.white.withValues(alpha: 0.20),
                                    child: const SizedBox.expand(),
                                  ),
                                  FractionallySizedBox(
                                    widthFactor: _progressFill.value.clamp(
                                      0.0,
                                      1.0,
                                    ),
                                    alignment: Alignment.centerLeft,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            SaicPalette.darkBlue,
                                            isDark
                                                ? SaicPalette.darkAmber
                                                : SaicPalette.brandOrange,
                                          ],
                                        ),
                                      ),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: isCompact ? 6 : 12),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Paints motion-graphics accents over the campus photo:
/// - Architectural corner viewfinder brackets that lock into place
/// - Subtle upward architectural scanline during the opening reveal
/// - Diagonal specular light sweep gliding across the building glass facade
/// - Kinetic geometric arcs and floating accent nodes
class _SplashMotionGraphicsPainter extends CustomPainter {
  const _SplashMotionGraphicsPainter({
    required this.reveal,
    required this.sweep,
    required this.progress,
    required this.accentColor,
  });

  final double reveal;
  final double sweep;
  final double progress;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Diagonal glass-facade specular light sweep (active during 0 < sweep < 1)
    if (sweep > 0.01 && sweep < 0.99) {
      final bandWidth = w * 0.42;
      final startX = -bandWidth + (w + bandWidth * 2.2) * sweep;
      final sweepAlpha = math.sin(sweep * math.pi) * 0.22;
      final rect = Rect.fromLTWH(startX, 0, bandWidth, h);

      canvas.save();
      canvas.translate(w / 2, h / 2);
      canvas.rotate(-0.32);
      canvas.translate(-w / 2, -h / 2);

      final beamPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: sweepAlpha),
            SaicPalette.darkBlue.withValues(alpha: sweepAlpha * 0.7),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.45, 0.65, 1.0],
        ).createShader(rect);
      canvas.drawRect(rect, beamPaint);
      canvas.restore();
    }

    // 2. Subtle architectural scanline rising during initial reveal
    if (reveal > 0.02 && reveal < 0.98) {
      final scanY = lerpDouble(h * 0.82, h * 0.14, reveal) ?? h * 0.5;
      final scanAlpha = math.sin(reveal * math.pi) * 0.55;
      final scanPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            SaicPalette.darkBlue.withValues(alpha: scanAlpha),
            accentColor.withValues(alpha: scanAlpha),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, scanY - 1, w, 2))
        ..strokeWidth = 1.6;
      canvas.drawLine(
        Offset(w * 0.08, scanY),
        Offset(w * 0.92, scanY),
        scanPaint,
      );
    }

    // 3. Corner architectural viewfinder brackets sliding in
    final inset = lerpDouble(34.0, 18.0, reveal) ?? 18.0;
    final bracketLen = 22.0 * reveal;
    if (bracketLen > 1.0) {
      final bracketPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.34 * reveal)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;

      final topY = inset + 28;
      final bottomY = h - inset - 16;

      // Top-left
      canvas.drawPath(
        Path()
          ..moveTo(inset, topY + bracketLen)
          ..lineTo(inset, topY)
          ..lineTo(inset + bracketLen, topY),
        bracketPaint,
      );
      // Top-right
      canvas.drawPath(
        Path()
          ..moveTo(w - inset - bracketLen, topY)
          ..lineTo(w - inset, topY)
          ..lineTo(w - inset, topY + bracketLen),
        bracketPaint,
      );
      // Bottom-left
      canvas.drawPath(
        Path()
          ..moveTo(inset, bottomY - bracketLen)
          ..lineTo(inset, bottomY)
          ..lineTo(inset + bracketLen, bottomY),
        bracketPaint,
      );
      // Bottom-right
      canvas.drawPath(
        Path()
          ..moveTo(w - inset - bracketLen, bottomY)
          ..lineTo(w - inset, bottomY)
          ..lineTo(w - inset, bottomY - bracketLen),
        bracketPaint,
      );
    }

    // 4. Kinetic orbiting geometric arcs in upper sky region
    final arcCenter = Offset(w * 0.86, h * 0.14);
    final arcRadius = 46.0 + (10.0 * reveal);
    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18 * reveal)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: arcCenter, radius: arcRadius),
      -math.pi * 0.25 + (progress * 0.85),
      math.pi * 0.65,
      false,
      arcPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: arcCenter, radius: arcRadius * 0.68),
      math.pi * 0.60 - (progress * 0.65),
      math.pi * 0.55,
      false,
      Paint()
        ..color = accentColor.withValues(alpha: 0.48 * reveal)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );

    // 5. Floating kinetic accent nodes
    final nodeOpacity = 0.72 * reveal;
    final drift = (1.0 - progress) * 14.0;
    canvas.drawCircle(
      Offset(w * 0.14, h * 0.24 + drift),
      4.0,
      Paint()..color = accentColor.withValues(alpha: nodeOpacity),
    );
    canvas.drawCircle(
      Offset(w * 0.88, h * 0.26 - drift * 0.6),
      3.0,
      Paint()..color = Colors.white.withValues(alpha: nodeOpacity * 0.8),
    );
    canvas.drawCircle(
      Offset(w * 0.18, h * 0.70 + drift * 0.8),
      2.6,
      Paint()..color = SaicPalette.darkBlue.withValues(alpha: nodeOpacity),
    );
  }

  @override
  bool shouldRepaint(covariant _SplashMotionGraphicsPainter oldDelegate) =>
      reveal != oldDelegate.reveal ||
      sweep != oldDelegate.sweep ||
      progress != oldDelegate.progress ||
      accentColor != oldDelegate.accentColor;
}
