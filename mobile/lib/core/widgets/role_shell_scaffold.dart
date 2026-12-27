import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../motion/saic_motion_widgets.dart';
import 'saic_app_bar.dart';
import 'saic_brand_logo.dart';

class RoleDestination {
  const RoleDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class RoleCenterAction {
  const RoleCenterAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isActive = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isActive;
}

/// Shared shell context exposing the global profile drawer trigger and
/// bottom floating dock clearance to nested student/teacher screens.
class RoleShellScope extends InheritedWidget {
  const RoleShellScope({
    super.key,
    required this.bottomDockClearance,
    this.openProfileDrawer,
    required super.child,
  });

  final VoidCallback? openProfileDrawer;
  final double bottomDockClearance;

  static RoleShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RoleShellScope>();

  @override
  bool updateShouldNotify(covariant RoleShellScope oldWidget) =>
      openProfileDrawer != oldWidget.openProfileDrawer ||
      bottomDockClearance != oldWidget.bottomDockClearance;
}

/// Responsive role-based navigation shell preserving tab branch state.
/// Renders a transparent floating liquid navigation capsule on phones (< 720dp)
/// and NavigationRail on tablets, and optionally hosts a global profile drawer.
class RoleShellScaffold extends StatefulWidget {
  const RoleShellScaffold({
    super.key,
    required this.navigationShell,
    required this.destinations,
    this.glassNavigation = false,
    this.profileDrawer,
    this.centerAction,
  });

  final StatefulNavigationShell navigationShell;
  final List<RoleDestination> destinations;
  final bool glassNavigation;
  final Widget? profileDrawer;
  final RoleCenterAction? centerAction;

  @override
  State<RoleShellScaffold> createState() => _RoleShellScaffoldState();
}

class _RoleShellScaffoldState extends State<RoleShellScaffold> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final Map<int, ScrollPosition> _verticalPositionsByBranch = {};

  void _openProfileDrawer() {
    if (widget.profileDrawer == null) return;
    _scaffoldKey.currentState?.openDrawer();
  }

  void _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical ||
        notification.context == null) {
      return;
    }
    final position = Scrollable.maybeOf(notification.context!)?.position;
    if (position != null) {
      _verticalPositionsByBranch[widget.navigationShell.currentIndex] =
          position;
    }
  }

  @override
  void initState() {
    super.initState();
    SaicScrollMotion.setScope(widget.navigationShell.currentIndex);
  }

  void _syncScrollScopeForBranch(int index) {
    final pos = _verticalPositionsByBranch[index];
    final disableMotion = SaicMotion.isReduced(context);
    if (pos != null && pos.hasPixels && pos.hasContentDimensions) {
      SaicScrollMotion.setScope(
        index,
        initialProgress: disableMotion
            ? 0.0
            : (pos.pixels / 180).clamp(0.0, 1.0),
      );
    } else {
      SaicScrollMotion.setScope(index, initialProgress: 0.0);
    }
  }

  void _onSelect(int index) {
    final isReselected = index == widget.navigationShell.currentIndex;
    widget.navigationShell.goBranch(index, initialLocation: isReselected);
    if (!isReselected) {
      HapticFeedback.selectionClick();
      _syncScrollScopeForBranch(index);
      return;
    }

    final position = _verticalPositionsByBranch[index];
    if (position == null ||
        !position.hasPixels ||
        !position.hasContentDimensions) {
      SaicScrollMotion.reset();
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(0);
      SaicScrollMotion.reset();
    } else {
      position.animateTo(
        0,
        duration: SaicMotion.entrance,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget? _buildDrawer(BuildContext context) {
    final drawerChild = widget.profileDrawer;
    if (drawerChild == null) return null;
    final panelWidth = (MediaQuery.sizeOf(context).width * 0.88).clamp(
      0.0,
      360.0,
    );
    return Drawer(
      width: panelWidth,
      clipBehavior: Clip.antiAlias,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: drawerChild,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 720;
        final drawerCallback = widget.profileDrawer != null
            ? _openProfileDrawer
            : null;
        if (useRail) {
          return RoleShellScope(
            openProfileDrawer: drawerCallback,
            bottomDockClearance: 0,
            child: Scaffold(
              key: _scaffoldKey,
              drawer: _buildDrawer(context),
              body: Row(
                children: [
                  NavigationRail(
                    leading: const Padding(
                      padding: EdgeInsets.only(bottom: 20, top: 12),
                      child: SaicBrandLogo(size: 40, borderRadius: 12),
                    ),
                    selectedIndex: widget.navigationShell.currentIndex,
                    onDestinationSelected: _onSelect,
                    labelType: NavigationRailLabelType.all,
                    destinations: widget.destinations
                        .map(
                          (d) => NavigationRailDestination(
                            icon: Icon(d.icon),
                            selectedIcon: _AnimatedNavIcon(
                              icon: d.selectedIcon,
                              selected: true,
                            ),
                            label: Text(d.label),
                          ),
                        )
                        .toList(),
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        _onScroll(notification);
                        return false;
                      },
                      child: SaicTabTransition(
                        currentIndex: widget.navigationShell.currentIndex,
                        child: widget.navigationShell,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final bottomSafeInset = MediaQuery.viewPaddingOf(context).bottom;
        final extraFabClearance =
            widget.centerAction != null && widget.destinations.length == 4
            ? 14.0
            : 0.0;
        final dockClearance =
            SaicLayout.navigationDockHeight +
            extraFabClearance +
            (bottomSafeInset > SaicLayout.navigationDockGap
                ? bottomSafeInset
                : SaicLayout.navigationDockGap);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final scheme = Theme.of(context).colorScheme;

        return RoleShellScope(
          openProfileDrawer: drawerCallback,
          bottomDockClearance: dockClearance + SaicSpacing.md,
          child: Scaffold(
            key: _scaffoldKey,
            drawer: _buildDrawer(context),
            extendBody: true,
            body: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                _onScroll(notification);
                return false;
              },
              child: SaicTabTransition(
                currentIndex: widget.navigationShell.currentIndex,
                child: widget.navigationShell,
              ),
            ),
            bottomNavigationBar: SafeArea(
              minimum: const EdgeInsets.fromLTRB(
                SaicSpacing.md,
                0,
                SaicSpacing.md,
                SaicLayout.navigationDockGap,
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 1.0,
                child: widget.centerAction != null &&
                        widget.destinations.length == 4
                    ? _CenteredFabPillDock(
                        selectedIndex: widget.navigationShell.currentIndex,
                        destinations: widget.destinations,
                        onDestinationSelected: _onSelect,
                        centerAction: widget.centerAction!,
                      )
                    : Container(
                        constraints: const BoxConstraints(maxWidth: 520),
                        height: SaicLayout.navigationDockHeight,
                        decoration: BoxDecoration(
                          color: isDark
                              ? SaicSurfaceColors.darkElevated
                              : SaicSurfaceColors.lightContent,
                          borderRadius: BorderRadius.circular(36),
                          border: Border.all(
                            color: scheme.outlineVariant.withValues(
                              alpha: isDark ? 0.85 : 0.9,
                            ),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? Colors.black.withValues(alpha: .34)
                                  : SaicPalette.skyPrimary.withValues(
                                      alpha: .12,
                                    ),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(36),
                          child: SaicFloatingLiquidNavBar(
                            selectedIndex: widget.navigationShell.currentIndex,
                            destinations: widget.destinations,
                            onDestinationSelected: _onSelect,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Reusable floating capsule navigation bar with a single-controller liquid /
/// water-drop morphing active indicator that smoothly handles rapid switching
/// and honors reduced-motion preferences.
class SaicFloatingLiquidNavBar extends StatefulWidget {
  const SaicFloatingLiquidNavBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
    this.height = SaicLayout.navigationDockHeight,
  });

  final int selectedIndex;
  final List<RoleDestination> destinations;
  final ValueChanged<int> onDestinationSelected;
  final double height;

  @override
  State<SaicFloatingLiquidNavBar> createState() =>
      _SaicFloatingLiquidNavBarState();
}

class _SaicFloatingLiquidNavBarState extends State<SaicFloatingLiquidNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late double _fromPos;
  late double _toPos;

  @override
  void initState() {
    super.initState();
    _fromPos = widget.selectedIndex.toDouble();
    _toPos = widget.selectedIndex.toDouble();
    _controller = AnimationController(
      vsync: this,
      duration: SaicMotion.emphasized,
      value: 1.0,
    );
  }

  double _currentCenterPos() {
    final t = Curves.easeInOutCubic.transform(_controller.value);
    return _fromPos + (_toPos - _fromPos) * t;
  }

  @override
  void didUpdateWidget(covariant SaicFloatingLiquidNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex == oldWidget.selectedIndex &&
        widget.destinations.length == oldWidget.destinations.length) {
      return;
    }

    final target = widget.selectedIndex
        .clamp(0, math.max(0, widget.destinations.length - 1))
        .toDouble();

    if (SaicMotion.isReduced(context) ||
        widget.destinations.length != oldWidget.destinations.length) {
      _fromPos = target;
      _toPos = target;
      _controller.value = 1.0;
      return;
    }

    // Capture the live interpolated position so rapid taps redirect fluidly
    // without snapping or flickering.
    _fromPos = _currentCenterPos();
    _toPos = target;
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final indicatorColor = isDark ? scheme.primary : SaicPalette.brandGreenDark;
    final selectedIconColor = isDark ? scheme.onPrimary : Colors.white;
    final unselectedIconColor = isDark
        ? scheme.onSurfaceVariant
        : SaicPalette.charcoal;
    final selectedLabelColor = isDark
        ? scheme.primary
        : SaicPalette.brandGreenDark;
    final unselectedLabelColor = isDark
        ? scheme.onSurfaceVariant
        : SaicPalette.charcoal;
    final count = widget.destinations.length;

    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _LiquidNavIndicatorPainter(
                    count: count,
                    fromPos: _fromPos,
                    toPos: _toPos,
                    progress: _controller.value,
                    color: indicatorColor,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < count; i++)
                Expanded(
                  child: _LiquidNavItem(
                    destination: widget.destinations[i],
                    selected: i == widget.selectedIndex,
                    selectedIconColor: selectedIconColor,
                    unselectedIconColor: unselectedIconColor,
                    selectedLabelColor: selectedLabelColor,
                    unselectedLabelColor: unselectedLabelColor,
                    onTap: () => widget.onDestinationSelected(i),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LiquidNavItem extends StatelessWidget {
  const _LiquidNavItem({
    required this.destination,
    required this.selected,
    required this.selectedIconColor,
    required this.unselectedIconColor,
    required this.selectedLabelColor,
    required this.unselectedLabelColor,
    required this.onTap,
  });

  final RoleDestination destination;
  final bool selected;
  final Color selectedIconColor;
  final Color unselectedIconColor;
  final Color selectedLabelColor;
  final Color unselectedLabelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = SaicMotion.duration(context, SaicMotion.fast);
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(32),
            splashColor: selectedLabelColor.withValues(alpha: .08),
            highlightColor: selectedLabelColor.withValues(alpha: .04),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 32,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: duration,
                        switchInCurve: SaicMotion.standardCurve,
                        switchOutCurve: Curves.easeInCubic,
                        child: Icon(
                          selected
                              ? destination.selectedIcon
                              : destination.icon,
                          key: ValueKey<bool>(selected),
                          size: 22,
                          color: selected
                              ? selectedIconColor
                              : unselectedIconColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        destination.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: selected
                              ? selectedLabelColor
                              : unselectedLabelColor,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidNavIndicatorPainter extends CustomPainter {
  const _LiquidNavIndicatorPainter({
    required this.count,
    required this.fromPos,
    required this.toPos,
    required this.progress,
    required this.color,
  });

  final int count;
  final double fromPos;
  final double toPos;
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (count <= 0) return;

    final slotWidth = size.width / count;
    final restingWidth = math.min(slotWidth - 16.0, 64.0).clamp(36.0, 64.0);
    const restingHeight = 32.0;
    const centerY = 23.0;
    final t = progress.clamp(0.0, 1.0);
    final travel = toPos - fromPos;
    final moving = travel.abs() > 0.001 && t > 0.0 && t < 1.0;

    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;

    if (!moving) {
      final centerX = (toPos + 0.5) * slotWidth;
      final rect = Rect.fromCenter(
        center: Offset(centerX, centerY),
        width: restingWidth,
        height: restingHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(restingHeight / 2)),
        paint,
      );
      return;
    }

    // Leading edge accelerates ahead of the trailing edge so the droplet
    // organically stretches along its path before settling into a clean pill.
    final leadingT = Curves.easeOutCubic.transform(t);
    final trailingT = Curves.easeInCubic.transform(t);
    final movingRight = travel > 0;

    final startLeft = (fromPos + 0.5) * slotWidth - restingWidth / 2;
    final startRight = startLeft + restingWidth;
    final endLeft = (toPos + 0.5) * slotWidth - restingWidth / 2;
    final endRight = endLeft + restingWidth;

    final left = movingRight
        ? startLeft + (endLeft - startLeft) * trailingT
        : startLeft + (endLeft - startLeft) * leadingT;
    final right = movingRight
        ? startRight + (endRight - startRight) * leadingT
        : startRight + (endRight - startRight) * trailingT;

    final stretchRatio =
        ((right - left) - restingWidth).clamp(0.0, 240.0) /
        math.max(restingWidth, 1.0);
    final bulge = math.sin(math.pi * t);
    final endHeight = restingHeight * (1.0 - 0.14 * bulge);
    final waistPinch = (2.6 * bulge * stretchRatio.clamp(0.0, 1.4));
    final radius = endHeight / 2;
    final top = centerY - endHeight / 2;
    final bottom = centerY + endHeight / 2;
    final midX = (left + right) / 2;

    if (waistPinch < 0.25 || (right - left) <= endHeight + 6) {
      final rect = Rect.fromLTRB(left, top, right, bottom);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        paint,
      );
      return;
    }

    // Soft water-drop bridge with gentle waist taper while stretched.
    final path = Path()
      ..moveTo(left + radius, top)
      ..quadraticBezierTo(midX, top + waistPinch, right - radius, top)
      ..arcToPoint(
        Offset(right - radius, bottom),
        radius: Radius.circular(radius),
      )
      ..quadraticBezierTo(midX, bottom - waistPinch, left + radius, bottom)
      ..arcToPoint(Offset(left + radius, top), radius: Radius.circular(radius))
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidNavIndicatorPainter oldDelegate) =>
      count != oldDelegate.count ||
      fromPos != oldDelegate.fromPos ||
      toPos != oldDelegate.toPos ||
      progress != oldDelegate.progress ||
      color != oldDelegate.color;
}

class _AnimatedNavIcon extends StatelessWidget {
  const _AnimatedNavIcon({required this.icon, required this.selected});

  final IconData icon;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    if (!selected || SaicMotion.isReduced(context)) {
      return Icon(icon);
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey<IconData>(icon),
      tween: Tween<double>(begin: 0.88, end: 1.0),
      duration: SaicMotion.fast,
      curve: SaicMotion.standardCurve,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Icon(icon),
    );
  }
}

/// Floating white pill dock with 2 left tabs, elevated Cobalt-Blue center FAB,
/// and 2 right tabs matching the SAIC Student Portal reference.
class _CenteredFabPillDock extends StatelessWidget {
  const _CenteredFabPillDock({
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
    required this.centerAction,
  });

  final int selectedIndex;
  final List<RoleDestination> destinations;
  final ValueChanged<int> onDestinationSelected;
  final RoleCenterAction centerAction;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: SizedBox(
        height: SaicLayout.navigationDockHeight + 14,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: SaicLayout.navigationDockHeight,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? SaicSurfaceColors.darkElevated
                    : Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(36),
                border: Border.all(
                  color: isDark
                      ? scheme.outlineVariant.withValues(alpha: 0.85)
                      : Colors.white,
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.36)
                        : SaicPalette.skyPrimary.withValues(alpha: 0.14),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _PillDockTabItem(
                      destination: destinations[0],
                      selected: selectedIndex == 0,
                      onTap: () => onDestinationSelected(0),
                    ),
                  ),
                  Expanded(
                    child: _PillDockTabItem(
                      destination: destinations[1],
                      selected: selectedIndex == 1,
                      onTap: () => onDestinationSelected(1),
                    ),
                  ),
                  const SizedBox(width: 66),
                  Expanded(
                    child: _PillDockTabItem(
                      destination: destinations[2],
                      selected: selectedIndex == 2,
                      onTap: () => onDestinationSelected(2),
                    ),
                  ),
                  Expanded(
                    child: _PillDockTabItem(
                      destination: destinations[3],
                      selected: selectedIndex == 3,
                      onTap: () => onDestinationSelected(3),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 0,
              child: Semantics(
                button: true,
                label: centerAction.tooltip,
                child: Tooltip(
                  message: centerAction.tooltip,
                  child: SaicPressable(
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          centerAction.onTap();
                        },
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                SaicPalette.skyLight,
                                SaicPalette.skyPrimary,
                              ],
                            ),
                            border: Border.all(
                              color: isDark
                                  ? SaicSurfaceColors.darkElevated
                                  : Colors.white,
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: SaicPalette.skyPrimary.withValues(
                                  alpha: 0.36,
                                ),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Icon(
                            centerAction.icon,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillDockTabItem extends StatelessWidget {
  const _PillDockTabItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final RoleDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final activeBg = isDark
        ? scheme.primary.withValues(alpha: 0.22)
        : SaicPalette.skySoft;
    final activeFg = scheme.primary;
    final inactiveFg = scheme.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: ExcludeSemantics(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(28),
            child: Center(
              child: AnimatedContainer(
                duration: SaicMotion.duration(context, SaicMotion.fast),
                curve: SaicMotion.standardCurve,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: selected ? activeBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      size: 21,
                      color: selected ? activeFg : inactiveFg,
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        destination.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: selected ? activeFg : inactiveFg,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
