import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_vector_scene.dart';
import '../../../core/widgets/saic_brand_logo.dart';

/// Shared Hero tag synchronizing the Splash logo into the Sign In screen logo.
const String saicBrandLogoHeroTag = 'saic-main-logo';

/// Exact sky-blue color matching Android native launch_background (#0A6BE0)
/// and the upper sky of [SplashScreen.buildingAssetPath].
const Color saicSkyLaunchColor = Color(0xFF0A6BE0);

/// Shared layout constants locking the SAIC logo badge at the exact same
/// coordinates on SplashScreen (end state) and LoginScreen.
const double saicAuthLogoTopOffset = 32.0;
const double saicAuthLogoEmblemSize = 76.0;
const double saicAuthLogoPadding = 6.0;
const double saicAuthLogoRadius = 22.0;

/// Shared rounded white crest badge used by both [SplashScreen] and
/// [LoginScreen] so the logo stays pixel-identical across the transition.
class SaicAuthLogoBadge extends StatelessWidget {
  const SaicAuthLogoBadge({
    super.key,
    this.emblemSize = saicAuthLogoEmblemSize,
    this.padding = saicAuthLogoPadding,
    this.borderRadius = saicAuthLogoRadius,
    this.shadowOpacity = 0.24,
  });

  final double emblemSize;
  final double padding;
  final double borderRadius;
  final double shadowOpacity;

  @override
  Widget build(BuildContext context) {
    final innerRadius = (borderRadius - padding).clamp(8.0, borderRadius);
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: SaicPalette.skyPrimary.withValues(alpha: 0.42),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: shadowOpacity),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: SaicCampusEmblem(
        size: emblemSize,
        borderRadius: innerRadius,
      ),
    );
  }
}

/// Seamless Single-Logo Splash Screen:
/// - Frame 1 (t = 0.0) matches the native Android splash pixel-for-pixel:
///   solid Sky Blue (#0A6BE0) with the centered 104dp rounded white SIMT badge.
/// - Smoothly fades in the illustrated SAIC campus building behind the logo
///   while the exact same logo glides up to [saicAuthLogoTopOffset].
/// - Hands off to LoginScreen with the logo locked at the exact same position.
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
  late final Animation<double> _bgFade;
  late final Animation<double> _bgScale;
  late final Animation<double> _logoGlide;
  late final Animation<double> _textFade;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _bgFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.52, curve: Curves.easeOutCubic),
    );
    _bgScale = Tween<double>(begin: 1.05, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.72, curve: SaicMotion.standardCurve),
      ),
    );
    _logoGlide = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.05, 0.65, curve: Curves.easeInOutCubicEmphasized),
    );
    _textFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 0.85, curve: Curves.easeOut),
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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: saicSkyLaunchColor,
        body: SaicVectorCanopy(
          pose: SaicVectorPose.splash,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final glideT = _logoGlide.value;
              final emblemSize = lerpDouble(
                84.0,
                saicAuthLogoEmblemSize,
                glideT,
              )!;
              final badgePadding = lerpDouble(
                10.0,
                saicAuthLogoPadding,
                glideT,
              )!;
              final badgeRadius = lerpDouble(
                24.0,
                saicAuthLogoRadius,
                glideT,
              )!;
              final outerSize = emblemSize + badgePadding * 2;

              return Stack(
                fit: StackFit.expand,
                children: [
                  // Solid Sky Blue base matching native Android launch screen
                  const ColoredBox(color: saicSkyLaunchColor),

                  // Full-bleed illustrated SAIC campus building fading in
                  FadeTransition(
                    opacity: _bgFade,
                    child: ClipRect(
                      child: Transform.scale(
                        scale: _bgScale.value,
                        alignment: Alignment.center,
                        child: Image.asset(
                          SplashScreen.buildingAssetPath,
                          fit: BoxFit.cover,
                          alignment: Alignment.center,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: saicSkyLaunchColor,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Atmospheric sky & greenery scrim
                  FadeTransition(
                    opacity: _bgFade,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.38, 0.65, 1.0],
                          colors: [
                            SaicPalette.skyDeep.withValues(alpha: 0.34),
                            SaicPalette.skyPrimary.withValues(alpha: 0.08),
                            Colors.transparent,
                            const Color(0xFF04261C).withValues(alpha: 0.86),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Synchronized logo glide + title + bottom progress
                  SafeArea(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final centerTop =
                            ((constraints.maxHeight - outerSize) / 2).clamp(
                              saicAuthLogoTopOffset,
                              constraints.maxHeight,
                            );
                        final logoTop = lerpDouble(
                          centerTop,
                          saicAuthLogoTopOffset,
                          glideT,
                        )!;
                        final titleTop =
                            saicAuthLogoTopOffset +
                            (saicAuthLogoEmblemSize + saicAuthLogoPadding * 2) +
                            16.0;

                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            // Title below upper-sky badge (fades in after glide)
                            Positioned(
                              top: titleTop,
                              left: 24,
                              right: 24,
                              child: FadeTransition(
                                opacity: _textFade,
                                child: Text(
                                  'SAIC Institute of\nManagement & Technology',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    height: 1.22,
                                    letterSpacing: -0.2,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.45,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // Bottom greenery loader & tagline
                            Positioned(
                              left: 24,
                              right: 24,
                              bottom: 24,
                              child: FadeTransition(
                                opacity: _textFade,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox.square(
                                      dimension: 30,
                                      child: CircularProgressIndicator(
                                        value: Tween<double>(
                                          begin: 0.18,
                                          end: 1.0,
                                        ).evaluate(_controller),
                                        strokeWidth: 2.6,
                                        color: Colors.white,
                                        backgroundColor: Colors.white
                                            .withValues(alpha: 0.24),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      'Building a Better Tomorrow',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.94,
                                        ),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.3,
                                        shadows: [
                                          Shadow(
                                            color: Colors.black.withValues(
                                              alpha: 0.45,
                                            ),
                                            blurRadius: 8,
                                            offset: const Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Gliding Hero-tagged SIMT badge (always opacity 1.0)
                            Positioned(
                              top: logoTop,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: Hero(
                                  tag: saicBrandLogoHeroTag,
                                  child: SaicAuthLogoBadge(
                                    emblemSize: emblemSize,
                                    padding: badgePadding,
                                    borderRadius: badgeRadius,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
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
