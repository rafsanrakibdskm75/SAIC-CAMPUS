import 'dart:ui' show lerpDouble;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../widgets/saic_app_bar.dart';
import 'saic_vector_scene.dart';

/// Tracks the last vector pose family so redirect-driven route transitions
/// (Splash → Login, Login → Portal, Portal → Login) morph smoothly from the
/// exact preceding canopy geometry.
enum SaicCanopyOrigin { splash, login, portal, compact }

abstract final class SaicCanopyHeight {
  /// Responsive Login hero canopy height; compresses automatically on short
  /// viewports or when the soft keyboard is visible.
  static double loginHero(BuildContext context) {
    final media = MediaQuery.of(context);
    final available = media.size.height;
    final keyboardOpen = media.viewInsets.bottom > 0;
    if (keyboardOpen || available < 700) {
      return (media.padding.top + 148.0).clamp(150.0, 210.0);
    }
    return (available * 0.36).clamp(210.0, 310.0);
  }

  static double portalExpanded(BuildContext context) =>
      MediaQuery.paddingOf(context).top + SaicLayout.dashboardHeader;

  static double portalCompact(BuildContext context) =>
      MediaQuery.paddingOf(context).top + SaicLayout.compactHeader;
}

/// Reusable GoRouter `CustomTransitionPage` builders for SAIC CAMPUS.
abstract final class SaicRouteTransitions {
  static const ValueKey<String> morphCanopyKey = ValueKey<String>(
    'saic-auth-morph-canopy',
  );

  /// Subtle shared-axis horizontal slide + fade for nested push/pop routes.
  static CustomTransitionPage<T> layeredPush<T>({
    required GoRouterState state,
    required Widget child,
  }) {
    return CustomTransitionPage<T>(
      key: state.pageKey,
      child: _SaicRouteScrollScope(
        scopeKey: state.pageKey,
        child: child,
      ),
      transitionDuration: SaicMotion.standard,
      reverseTransitionDuration: const Duration(milliseconds: 200),
      transitionsBuilder: (context, animation, secondaryAnimation, builtChild) {
        if (SaicMotion.isReduced(context)) {
          return builtChild;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: SaicMotion.standardCurve,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: Tween<double>(begin: 0.0, end: 1.0).animate(
            CurvedAnimation(
              parent: animation,
              curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
            ),
          ),
          child: AnimatedBuilder(
            animation: curved,
            child: builtChild,
            builder: (context, inner) => Transform.translate(
              offset: Offset(24 * (1 - curved.value), 0),
              child: inner,
            ),
          ),
        );
      },
    );
  }

  /// Continuous solid-color vector canopy morph used across Auth ↔ Portal
  /// transitions (`Splash → Login`, `Login → Student/Teacher Home`,
  /// `Home → Login`, `Login → Pending`).
  static CustomTransitionPage<T> canopyMorph<T>({
    required GoRouterState state,
    required Widget child,
    required SaicCanopyOrigin from,
    required SaicCanopyOrigin to,
    Duration duration = SaicMotion.cinematic,
    Duration reverseDuration = const Duration(milliseconds: 400),
  }) {
    return CustomTransitionPage<T>(
      key: state.pageKey,
      child: child,
      transitionDuration: duration,
      reverseTransitionDuration: reverseDuration,
      transitionsBuilder: (context, animation, secondaryAnimation, builtChild) {
        if (SaicMotion.isReduced(context)) {
          return builtChild;
        }
        return _SaicCanopyMorphTransition(
          animation: animation,
          from: from,
          to: to,
          child: builtChild,
        );
      },
    );
  }
}

class _SaicCanopyMorphTransition extends StatelessWidget {
  const _SaicCanopyMorphTransition({
    required this.animation,
    required this.from,
    required this.to,
    required this.child,
  });

  final Animation<double> animation;
  final SaicCanopyOrigin from;
  final SaicCanopyOrigin to;
  final Widget child;

  SaicVectorPose _poseFor(SaicCanopyOrigin origin) {
    switch (origin) {
      case SaicCanopyOrigin.splash:
        return SaicVectorPose.splash;
      case SaicCanopyOrigin.login:
        return SaicVectorPose.loginHero;
      case SaicCanopyOrigin.portal:
        return SaicVectorPose.portalExpanded;
      case SaicCanopyOrigin.compact:
        return SaicVectorPose.portalCompact;
    }
  }

  double _heightFor(BuildContext context, SaicCanopyOrigin origin) {
    switch (origin) {
      case SaicCanopyOrigin.splash:
        return MediaQuery.sizeOf(context).height;
      case SaicCanopyOrigin.login:
        return SaicCanopyHeight.loginHero(context);
      case SaicCanopyOrigin.portal:
        return SaicCanopyHeight.portalExpanded(context);
      case SaicCanopyOrigin.compact:
        return SaicCanopyHeight.portalCompact(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fromPose = _poseFor(from);
    final toPose = _poseFor(to);
    final fromHeight = _heightFor(context, from);
    final toHeight = _heightFor(context, to);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark
        ? SaicSurfaceColors.darkPage
        : SaicSurfaceColors.lightPage;

    final canopyCurve = CurvedAnimation(
      parent: animation,
      curve: const Interval(
        0.06,
        0.82,
        curve: SaicMotion.emphasizedCurve,
      ),
    );
    final contentFade = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.40, 0.92, curve: SaicMotion.standardCurve),
    );
    final contentSlide = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.36, 0.96, curve: SaicMotion.standardCurve),
    );
    final overlayRelease = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.84, 1.0, curve: Curves.easeOut),
    );

    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, destination) {
        final t = animation.value;
        // Once settled at t == 1.0, render destination directly with zero overhead.
        if (t >= 0.999) {
          return destination!;
        }

        final morphT = canopyCurve.value;
        final currentPose = SaicVectorPose.lerp(fromPose, toPose, morphT);
        final currentHeight = lerpDouble(fromHeight, toHeight, morphT)!;
        final canopyOpacity = 1.0 - overlayRelease.value;
        final slideDistance = from == SaicCanopyOrigin.splash ? 0.0 : 18.0;

        return Stack(
          fit: StackFit.expand,
          children: [
            // Solid page canvas backing so no frame ever flashes transparent.
            ColoredBox(color: pageBg),
            // Destination screen rising smoothly into place.
            Opacity(
              opacity: contentFade.value,
              child: Transform.translate(
                offset: Offset(0, slideDistance * (1 - contentSlide.value)),
                child: destination,
              ),
            ),
            // Continuous solid-color vector canopy morphing from origin -> target.
            if (canopyOpacity > 0.001)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: currentHeight,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: canopyOpacity,
                    child: SaicVectorCanopy(
                      key: SaicRouteTransitions.morphCanopyKey,
                      pose: currentPose,
                      showSurfaceNotch: currentPose.overlapDepth > 0.5,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SaicRouteScrollScope extends StatefulWidget {
  const _SaicRouteScrollScope({
    required this.scopeKey,
    required this.child,
  });

  final Object scopeKey;
  final Widget child;

  @override
  State<_SaicRouteScrollScope> createState() => _SaicRouteScrollScopeState();
}

class _SaicRouteScrollScopeState extends State<_SaicRouteScrollScope> {
  @override
  void initState() {
    super.initState();
    SaicScrollMotion.pushScope(widget.scopeKey);
  }

  @override
  void dispose() {
    SaicScrollMotion.popScope(widget.scopeKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
