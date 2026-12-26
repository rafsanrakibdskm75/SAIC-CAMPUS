import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_vector_scene.dart';
import '../../../core/widgets/saic_brand_logo.dart';

/// Shared Hero tag synchronizing the Splash logo into the Sign In screen logo.
const String saicBrandLogoHeroTag = 'saic-main-logo';

/// Seamless zero-flash Splash Screen (Idea 1):
/// - Frame 1 matches the Android native LaunchTheme (#0C2348 + centered 118dp
///   rounded white SIMT badge) so the handoff from OS icon tap is invisible.
/// - Immediately reveals the SAIC campus building photo with a smooth zoom-fade
///   behind the centered logo.
/// - Hands off smoothly to LoginScreen where the logo rises via Hero and the
///   deep-navy Sign In dome slides up from the bottom.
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
  late final Animation<double> _logoPulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _bgFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.08, 0.65, curve: Curves.easeOutCubic),
    );
    _bgScale = Tween<double>(begin: 1.10, end: 1.01).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.08, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    // Subtle breathing settle on the centered logo (starts at 1.0 to match
    // Android native launch icon pixel-for-pixel on Frame 1).
    _logoPulse = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 1.045,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.045,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(_controller);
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
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: SaicPalette.brandNavyDark,
        body: SaicVectorCanopy(
          pose: SaicVectorPose.splash,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  // Solid Royal Navy base matching native launch screen (#0C2348)
                  const ColoredBox(color: SaicPalette.brandNavyDark),

                  // Campus building photo smoothly revealing behind the logo
                  FadeTransition(
                    opacity: _bgFade,
                    child: ClipRect(
                      child: Transform.scale(
                        scale: _bgScale.value,
                        alignment: const Alignment(0, -0.15),
                        child: Image.asset(
                          SplashScreen.buildingAssetPath,
                          fit: BoxFit.cover,
                          alignment: const Alignment(0, -0.15),
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),

                  // Soft navy atmospheric scrim
                  FadeTransition(
                    opacity: _bgFade,
                    child: ColoredBox(
                      color: SaicPalette.brandNavyDark.withValues(alpha: 0.24),
                    ),
                  ),

                  // Centered SAIC crest logo (starts at exact 118dp native size)
                  Center(
                    child: ScaleTransition(
                      scale: _logoPulse,
                      child: Hero(
                        tag: saicBrandLogoHeroTag,
                        child: Container(
                          width: 118,
                          height: 118,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.28),
                                blurRadius: 26,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const SaicCampusEmblem(
                            size: 102,
                            borderRadius: 22,
                          ),
                        ),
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
