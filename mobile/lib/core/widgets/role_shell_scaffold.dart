import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../motion/saic_motion_widgets.dart';
import 'saic_app_bar.dart';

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

/// Responsive role-based navigation shell preserving tab branch state.
/// Renders bottom NavigationBar on phones (< 720dp) and NavigationRail on tablets.
class RoleShellScaffold extends StatefulWidget {
  const RoleShellScaffold({
    super.key,
    required this.navigationShell,
    required this.destinations,
    this.glassNavigation = false,
  });

  final StatefulNavigationShell navigationShell;
  final List<RoleDestination> destinations;
  final bool glassNavigation;

  @override
  State<RoleShellScaffold> createState() => _RoleShellScaffoldState();
}

class _RoleShellScaffoldState extends State<RoleShellScaffold> {
  final Map<int, ScrollPosition> _verticalPositionsByBranch = {};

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

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 720;
        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  leading: Padding(
                    padding: const EdgeInsets.only(bottom: 20, top: 12),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.school_rounded,
                        color: Theme.of(context).colorScheme.onPrimary,
                        size: 22,
                      ),
                    ),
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
          );
        }

        final bottomSafeInset = MediaQuery.viewPaddingOf(context).bottom;
        final dockClearance =
            SaicLayout.navigationDockHeight +
            (bottomSafeInset > SaicLayout.navigationDockGap
                ? bottomSafeInset
                : SaicLayout.navigationDockGap);
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final navigationBar = NavigationBar(
          height: SaicLayout.navigationDockHeight,
          animationDuration: SaicMotion.duration(context, SaicMotion.standard),
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          selectedIndex: widget.navigationShell.currentIndex,
          onDestinationSelected: _onSelect,
          destinations: widget.destinations
              .map(
                (d) => NavigationDestination(
                  icon: Icon(d.icon),
                  selectedIcon: _AnimatedNavIcon(
                    icon: d.selectedIcon,
                    selected: true,
                  ),
                  label: d.label,
                ),
              )
              .toList(),
        );

        return Scaffold(
          body: Padding(
            padding: EdgeInsets.only(bottom: dockClearance),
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
          extendBody: true,
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(
              SaicSpacing.xl,
              0,
              SaicSpacing.xl,
              SaicLayout.navigationDockGap,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 520),
                height: SaicLayout.navigationDockHeight,
                decoration: BoxDecoration(
                  color: isDark
                      ? SaicSurfaceColors.darkElevated
                      : SaicSurfaceColors.lightContent,
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? .28 : .10,
                      ),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(36),
                  child: navigationBar,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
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
