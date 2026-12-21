import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

/// Immutable geometric pose describing the four solid-color vector primitives
/// shared across Splash, Login, Student/Teacher Dashboards, and compact pages.
///
/// Coordinates for [haloCenter], [primaryNode], and [secondaryNode] are
/// normalized to `(0..1, 0..1)` relative to the painted canvas size so poses
/// interpolate cleanly across arbitrary phone and tablet viewports.
@immutable
class SaicVectorPose {
  const SaicVectorPose({
    required this.bottomRadius,
    required this.overlapDepth,
    required this.scale,
    required this.haloCenter,
    required this.haloRadius,
    required this.waveStartX,
    required this.waveControlX,
    required this.waveControlY,
    required this.waveEndY,
    required this.primaryNode,
    required this.primaryNodeRadius,
    required this.secondaryNode,
    required this.secondaryNodeRadius,
  });

  final double bottomRadius;
  final double overlapDepth;
  final double scale;
  final Offset haloCenter;
  final double haloRadius;
  final double waveStartX;
  final double waveControlX;
  final double waveControlY;
  final double waveEndY;
  final Offset primaryNode;
  final double primaryNodeRadius;
  final Offset secondaryNode;
  final double secondaryNodeRadius;

  /// Full-screen Splash resting pose.
  static const SaicVectorPose splash = SaicVectorPose(
    bottomRadius: 0,
    overlapDepth: 0,
    scale: 1.25,
    haloCenter: Offset(0.84, 0.16),
    haloRadius: 112,
    waveStartX: 0.42,
    waveControlX: 0.66,
    waveControlY: 0.72,
    waveEndY: 0.68,
    primaryNode: Offset(0.88, 0.24),
    primaryNodeRadius: 10,
    secondaryNode: Offset(0.16, 0.74),
    secondaryNodeRadius: 6,
  );

  /// Login screen solid-color hero canopy pose (~36% viewport height).
  static const SaicVectorPose loginHero = SaicVectorPose(
    bottomRadius: 34,
    overlapDepth: 0,
    scale: 1.12,
    haloCenter: Offset(0.86, 0.24),
    haloRadius: 92,
    waveStartX: 0.52,
    waveControlX: 0.72,
    waveControlY: 0.44,
    waveEndY: 0.58,
    primaryNode: Offset(0.90, 0.34),
    primaryNodeRadius: 8.5,
    secondaryNode: Offset(0.18, 0.36),
    secondaryNodeRadius: 5.0,
  );

  /// Student and Teacher dashboard expanded header pose (148dp).
  static const SaicVectorPose portalExpanded = SaicVectorPose(
    bottomRadius: 28,
    overlapDepth: 30,
    scale: 1.0,
    haloCenter: Offset(0.83, 0.20),
    haloRadius: 74,
    waveStartX: 0.62,
    waveControlX: 0.74,
    waveControlY: 0.38,
    waveEndY: 0.55,
    primaryNode: Offset(0.94, 0.30),
    primaryNodeRadius: 7.0,
    secondaryNode: Offset(0.73, 0.43),
    secondaryNodeRadius: 4.0,
  );

  /// Nested and secondary page compact header pose (82dp).
  static const SaicVectorPose portalCompact = SaicVectorPose(
    bottomRadius: 28,
    overlapDepth: 30,
    scale: 0.68,
    haloCenter: Offset(0.83, 0.20),
    haloRadius: 50.32,
    waveStartX: 0.62,
    waveControlX: 0.74,
    waveControlY: 0.38,
    waveEndY: 0.55,
    primaryNode: Offset(0.94, 0.30),
    primaryNodeRadius: 4.76,
    secondaryNode: Offset(0.73, 0.43),
    secondaryNodeRadius: 2.72,
  );

  static SaicVectorPose lerp(SaicVectorPose a, SaicVectorPose b, double t) {
    final clamped = t.clamp(0.0, 1.0);
    return SaicVectorPose(
      bottomRadius: lerpDouble(a.bottomRadius, b.bottomRadius, clamped)!,
      overlapDepth: lerpDouble(a.overlapDepth, b.overlapDepth, clamped)!,
      scale: lerpDouble(a.scale, b.scale, clamped)!,
      haloCenter: Offset.lerp(a.haloCenter, b.haloCenter, clamped)!,
      haloRadius: lerpDouble(a.haloRadius, b.haloRadius, clamped)!,
      waveStartX: lerpDouble(a.waveStartX, b.waveStartX, clamped)!,
      waveControlX: lerpDouble(a.waveControlX, b.waveControlX, clamped)!,
      waveControlY: lerpDouble(a.waveControlY, b.waveControlY, clamped)!,
      waveEndY: lerpDouble(a.waveEndY, b.waveEndY, clamped)!,
      primaryNode: Offset.lerp(a.primaryNode, b.primaryNode, clamped)!,
      primaryNodeRadius: lerpDouble(
        a.primaryNodeRadius,
        b.primaryNodeRadius,
        clamped,
      )!,
      secondaryNode: Offset.lerp(a.secondaryNode, b.secondaryNode, clamped)!,
      secondaryNodeRadius: lerpDouble(
        a.secondaryNodeRadius,
        b.secondaryNodeRadius,
        clamped,
      )!,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SaicVectorPose &&
        bottomRadius == other.bottomRadius &&
        overlapDepth == other.overlapDepth &&
        scale == other.scale &&
        haloCenter == other.haloCenter &&
        haloRadius == other.haloRadius &&
        waveStartX == other.waveStartX &&
        waveControlX == other.waveControlX &&
        waveControlY == other.waveControlY &&
        waveEndY == other.waveEndY &&
        primaryNode == other.primaryNode &&
        primaryNodeRadius == other.primaryNodeRadius &&
        secondaryNode == other.secondaryNode &&
        secondaryNodeRadius == other.secondaryNodeRadius;
  }

  @override
  int get hashCode => Object.hash(
    bottomRadius,
    overlapDepth,
    scale,
    haloCenter,
    haloRadius,
    waveStartX,
    waveControlX,
    waveControlY,
    waveEndY,
    primaryNode,
    primaryNodeRadius,
    secondaryNode,
    secondaryNodeRadius,
  );
}

/// Paints the shared SAIC solid-color vector canopy using [SaicVectorPose] and
/// optional multi-layer scroll parallax.
class SaicVectorScenePainter extends CustomPainter {
  const SaicVectorScenePainter({
    required this.pose,
    required this.dark,
    required this.surfaceColor,
    this.progress = 0,
    this.showSurfaceNotch = true,
    this.useGreenDarkPalette = false,
  });

  final SaicVectorPose pose;
  final bool dark;
  final Color surfaceColor;
  final double progress;
  final bool showSurfaceNotch;
  final bool useGreenDarkPalette;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final vectorColor = dark
        ? (useGreenDarkPalette
              ? SaicPalette.darkGreenVector
              : SaicPalette.darkVector)
        : SaicPalette.lightVector;
    final vectorPaint = Paint()..color = vectorColor.withValues(alpha: .44);
    final accentPaint = Paint()
      ..color = dark && !useGreenDarkPalette
          ? SaicPalette.darkBlue
          : SaicPalette.brandOrange;
    final haloPaint = Paint()
      ..color =
          (dark && !useGreenDarkPalette ? SaicPalette.darkBlue : Colors.white)
              .withValues(alpha: dark ? .10 : .08);

    // 1. Orbital Halo (slow background parallax layer)
    canvas.drawCircle(
      Offset(
        size.width * pose.haloCenter.dx + (p * 6),
        size.height * pose.haloCenter.dy - (p * 4),
      ),
      pose.haloRadius,
      haloPaint,
    );

    // 2. Primary Sweep Wave (control point gently lifts on scroll)
    final wavePath = Path()
      ..moveTo(size.width * pose.waveStartX + (p * 6), size.height)
      ..quadraticBezierTo(
        size.width * pose.waveControlX + (p * 8),
        size.height * pose.waveControlY - (p * 12),
        size.width,
        size.height * pose.waveEndY - (p * 5),
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(wavePath, vectorPaint);

    // 3. Primary Accent Node (foreground parallax arc)
    canvas.drawCircle(
      Offset(
        size.width * pose.primaryNode.dx - (p * 8),
        size.height * pose.primaryNode.dy - (p * 6),
      ),
      pose.primaryNodeRadius,
      accentPaint,
    );

    // 4. Secondary Counter-Node (subtle counter-parallax)
    canvas.drawCircle(
      Offset(
        size.width * pose.secondaryNode.dx + (p * 6),
        size.height * pose.secondaryNode.dy - (p * 3),
      ),
      pose.secondaryNodeRadius,
      accentPaint,
    );

    // 5. Asymmetric organic bottom-right wave surface sweep (matching reference)
    if (showSurfaceNotch && pose.overlapDepth > 0) {
      final overlap = pose.overlapDepth + (p * 18);
      final notchRadius = lerpDouble(26, 20, p)!;
      final surfaceTop = size.height - overlap;
      final rightSweepTop = (surfaceTop - 22 * (1 - p)).clamp(0.0, size.height);
      final surfacePaint = Paint()..color = surfaceColor;
      final surfacePath = Path()
        ..moveTo(0, size.height)
        ..lineTo(0, surfaceTop + notchRadius)
        ..quadraticBezierTo(0, surfaceTop, notchRadius, surfaceTop)
        ..lineTo(size.width * 0.66, surfaceTop)
        ..cubicTo(
          size.width * 0.76,
          surfaceTop,
          size.width * 0.76,
          rightSweepTop,
          size.width * 0.87,
          rightSweepTop,
        )
        ..quadraticBezierTo(
          size.width * 0.96,
          rightSweepTop,
          size.width,
          (rightSweepTop - 10 * (1 - p)).clamp(0.0, size.height),
        )
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(surfacePath, surfacePaint);
    }
  }

  @override
  bool shouldRepaint(covariant SaicVectorScenePainter oldDelegate) =>
      pose != oldDelegate.pose ||
      dark != oldDelegate.dark ||
      surfaceColor != oldDelegate.surfaceColor ||
      progress != oldDelegate.progress ||
      showSurfaceNotch != oldDelegate.showSurfaceNotch ||
      useGreenDarkPalette != oldDelegate.useGreenDarkPalette;
}

/// Reusable solid-color vector canopy isolated in a [RepaintBoundary].
class SaicVectorCanopy extends StatelessWidget {
  const SaicVectorCanopy({
    super.key,
    required this.pose,
    this.progress = 0,
    this.showSurfaceNotch = false,
    this.child,
  });

  final SaicVectorPose pose;
  final double progress;
  final bool showSurfaceNotch;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canopyColor = isDark
        ? SaicPalette.darkHeader
        : SaicPalette.brandGreenDark;
    final surfaceColor = Theme.of(context).colorScheme.surface;

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(pose.bottomRadius),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: canopyColor),
            CustomPaint(
              painter: SaicVectorScenePainter(
                pose: pose,
                dark: isDark,
                surfaceColor: surfaceColor,
                progress: progress,
                showSurfaceNotch: showSurfaceNotch,
              ),
              child: const SizedBox.expand(),
            ),
            ?child,
          ],
        ),
      ),
    );
  }
}
