import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

/// Restrained staggered entrance for key above-the-fold sections.
///
/// Items beyond [maxAnimatedIndex] render immediately without allocating an
/// animation controller so fast list scrolling stays responsive.
class SaicStaggeredEntrance extends StatefulWidget {
  const SaicStaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.maxAnimatedIndex = 5,
    this.offsetY = 8,
  });

  final Widget child;
  final int index;
  final int maxAnimatedIndex;
  final double offsetY;

  @override
  State<SaicStaggeredEntrance> createState() => _SaicStaggeredEntranceState();
}

class _SaicStaggeredEntranceState extends State<SaicStaggeredEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _animation;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final shouldAnimate =
        widget.index <= widget.maxAnimatedIndex &&
        !SaicMotion.isReduced(context);
    if (!shouldAnimate) return;

    final delayMs = widget.index.clamp(0, widget.maxAnimatedIndex) *
        SaicMotion.staggerStep.inMilliseconds;
    final entranceMs = SaicMotion.entrance.inMilliseconds;
    final totalMs = delayMs + entranceMs;
    final startFraction = totalMs == 0 ? 0.0 : delayMs / totalMs;

    final controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    _controller = controller;
    _animation = CurvedAnimation(
      parent: controller,
      curve: Interval(
        startFraction,
        1.0,
        curve: SaicMotion.standardCurve,
      ),
    );
    controller.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animation = _animation;
    if (animation == null || SaicMotion.isReduced(context)) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: animation,
      child: widget.child,
      builder: (context, child) {
        final v = animation.value;
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1 - v)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Adds subtle tactile press scale feedback without interfering with child
/// [InkWell], [FilledButton], or semantics.
class SaicPressable extends StatefulWidget {
  const SaicPressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.975,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<SaicPressable> createState() => _SaicPressableState();
}

class _SaicPressableState extends State<SaicPressable> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || SaicMotion.isReduced(context)) {
      return widget.child;
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: SaicMotion.micro,
        curve: SaicMotion.tactileCurve,
        child: widget.child,
      ),
    );
  }
}

/// Smoothly interpolates a [LinearProgressIndicator] value on load and updates.
class SaicAnimatedProgressBar extends StatelessWidget {
  const SaicAnimatedProgressBar({
    super.key,
    required this.value,
    this.minHeight = 4,
    this.backgroundColor,
    this.color,
    this.semanticsLabel,
    this.semanticsValue,
  });

  final double value;
  final double minHeight;
  final Color? backgroundColor;
  final Color? color;
  final String? semanticsLabel;
  final String? semanticsValue;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0).toDouble();
    final duration = SaicMotion.duration(context, SaicMotion.emphasized);

    return ClipRRect(
      borderRadius: BorderRadius.circular(SaicRadius.pill),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: target),
        duration: duration,
        curve: SaicMotion.standardCurve,
        builder: (context, animatedValue, _) => LinearProgressIndicator(
          value: animatedValue,
          minHeight: minHeight,
          backgroundColor: backgroundColor,
          color: color,
          semanticsLabel: semanticsLabel,
          semanticsValue: semanticsValue,
        ),
      ),
    );
  }
}

/// Wraps [Badge.count] with a subtle scale-pop when the unread count changes.
class SaicAnimatedBadge extends StatelessWidget {
  const SaicAnimatedBadge({
    super.key,
    required this.count,
    required this.child,
  });

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final badge = Badge.count(
      count: count,
      isLabelVisible: count > 0,
      child: child,
    );
    if (count <= 0 || SaicMotion.isReduced(context)) {
      return badge;
    }

    return TweenAnimationBuilder<double>(
      key: ValueKey<int>(count),
      tween: Tween<double>(begin: 0.86, end: 1.0),
      duration: SaicMotion.fast,
      curve: SaicMotion.standardCurve,
      builder: (context, scale, builtChild) =>
          Transform.scale(scale: scale, child: builtChild),
      child: badge,
    );
  }
}

/// Lightweight branch transition for `StatefulShellRoute.indexedStack` that
/// adds a subtle directional fade/nudge while keeping the underlying
/// [IndexedStack] mounted and preserving all tab scroll positions.
class SaicTabTransition extends StatefulWidget {
  const SaicTabTransition({
    super.key,
    required this.currentIndex,
    required this.child,
  });

  final int currentIndex;
  final Widget child;

  @override
  State<SaicTabTransition> createState() => _SaicTabTransitionState();
}

class _SaicTabTransitionState extends State<SaicTabTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SaicMotion.fast,
      value: 1.0,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: SaicMotion.standardCurve,
    );
  }

  @override
  void didUpdateWidget(covariant SaicTabTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _direction = widget.currentIndex > oldWidget.currentIndex ? 1 : -1;
      if (SaicMotion.isReduced(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (SaicMotion.isReduced(context)) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final v = _animation.value;
        return Opacity(
          opacity: 0.88 + (0.12 * v),
          child: Transform.translate(
            offset: Offset(6 * _direction * (1 - v), 0),
            child: child,
          ),
        );
      },
    );
  }
}
