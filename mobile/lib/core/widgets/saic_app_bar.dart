import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../motion/saic_motion_widgets.dart';
import '../motion/saic_vector_scene.dart';
import 'saic_brand_logo.dart';

class SaicPortalAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SaicPortalAppBar({
    super.key,
    required this.title,
    this.fullName,
    this.avatarUrl,
    this.onNotificationsPressed,
    this.unreadNotificationsCount = 0,
    this.onProfilePressed,
    this.extraActions = const <Widget>[],
  });

  final String title;
  final String? fullName;
  final String? avatarUrl;
  final VoidCallback? onNotificationsPressed;
  final int unreadNotificationsCount;
  final VoidCallback? onProfilePressed;
  final List<Widget> extraActions;

  String _initials(String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return 'SC';
    final parts = trimmed
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final bgColor = isDark
        ? SaicSurfaceColors.darkPage
        : SaicSurfaceColors.lightPage;

    return AppBar(
      toolbarHeight: 64,
      backgroundColor: bgColor,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle:
          (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          if (fullName != null && fullName!.isNotEmpty)
            Text(
              fullName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
      actions: [
        ...extraActions,
        if (onNotificationsPressed != null)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Semantics(
              button: true,
              label: l10n.notificationsTooltip,
              onTap: onNotificationsPressed,
              value: unreadNotificationsCount > 0
                  ? unreadNotificationsCount.toString()
                  : null,
              child: ExcludeSemantics(
                child: _CircleHeaderButton(
                  tooltip: l10n.notificationsTooltip,
                  onPressed: onNotificationsPressed!,
                  child: SaicAnimatedBadge(
                    count: unreadNotificationsCount,
                    child: Icon(
                      Icons.notifications_none_rounded,
                      size: 21,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (onProfilePressed != null)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _CircleHeaderButton(
              tooltip: l10n.profileTabLabel,
              onPressed: onProfilePressed!,
              child: _HeaderAvatar(
                avatarUrl: avatarUrl,
                initials: _initials(fullName),
                textColor: scheme.primary,
              ),
            ),
          ),
      ],
    );
  }
}

/// Collapsing dashboard header for scroll-heavy portal roots.
class SaicPortalSliverAppBar extends StatelessWidget {
  const SaicPortalSliverAppBar({
    super.key,
    required this.title,
    this.tagline,
    this.fullName,
    this.onNotificationsPressed,
    this.unreadNotificationsCount = 0,
    this.onProfilePressed,
  });

  final String title;
  final String? tagline;
  final String? fullName;
  final VoidCallback? onNotificationsPressed;
  final int unreadNotificationsCount;
  final VoidCallback? onProfilePressed;

  String _initials(String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return 'SC';
    final parts = trimmed
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtitleText = tagline ?? l10n.portalTagline;

    return SliverAppBar(
      pinned: true,
      expandedHeight: SaicLayout.dashboardHeader,
      collapsedHeight: SaicLayout.compactHeader,
      toolbarHeight: SaicLayout.compactHeader,
      backgroundColor: isDark
          ? SaicPalette.darkHeader
          : SaicPalette.brandGreenDark,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      actions: [
        if (onNotificationsPressed != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Semantics(
              button: true,
              label: l10n.notificationsTooltip,
              onTap: onNotificationsPressed,
              value: unreadNotificationsCount > 0
                  ? unreadNotificationsCount.toString()
                  : null,
              child: ExcludeSemantics(
                child: _CircleHeaderButton(
                  tooltip: l10n.notificationsTooltip,
                  onPressed: onNotificationsPressed!,
                  child: SaicAnimatedBadge(
                    count: unreadNotificationsCount,
                    child: Icon(
                      Icons.notifications_none_rounded,
                      size: 21,
                      color: isDark
                          ? SaicPalette.darkHeader
                          : SaicPalette.brandGreenDark,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (onProfilePressed != null)
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: _CircleHeaderButton(
              tooltip: l10n.profileTabLabel,
              onPressed: onProfilePressed!,
              child: Text(
                _initials(fullName),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isDark
                      ? SaicPalette.darkHeader
                      : SaicPalette.brandGreenDark,
                ),
              ),
            ),
          ),
      ],
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final expandedHeight = SaicLayout.dashboardHeader;
          final travel = expandedHeight - SaicLayout.compactHeader;
          final expanded =
              ((constraints.maxHeight -
                          MediaQuery.paddingOf(context).top -
                          SaicLayout.compactHeader) /
                      travel)
                  .clamp(0.0, 1.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: ValueListenableBuilder<double>(
                  valueListenable: SaicScrollMotion.progress,
                  // Keep the dashboard painter on the shared scroll signal.
                  builder: (context, progress, _) => CustomPaint(
                    painter: SaicHeaderVectorPainter(
                      progress: progress,
                      dark: isDark,
                      surfaceColor: isDark
                          ? SaicSurfaceColors.darkPage
                          : SaicSurfaceColors.lightPage,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 112,
                top: MediaQuery.paddingOf(context).top + 12 + (12 * expanded),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (expanded > 0.25) ...[
                          Opacity(
                            opacity: ((expanded - 0.25) / 0.75).clamp(0.0, 1.0),
                            child: const SaicBrandLogo(
                              size: 36,
                              borderRadius: 10,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Opacity(
                            opacity: ((expanded - 0.25) / 0.75).clamp(0.0, 1.0),
                            child: Container(
                              width: 1.5,
                              height: 30,
                              color: Colors.white.withValues(alpha: .42),
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle.lerp(
                              Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                              Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                              expanded,
                            )?.copyWith(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                    if (expanded > 0.35 && subtitleText.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Opacity(
                        opacity: ((expanded - 0.35) / 0.65).clamp(0.0, 1.0),
                        child: Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Colors.white.withValues(alpha: .84),
                                letterSpacing: 0.4,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class SaicPageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SaicPageAppBar({
    super.key,
    required this.title,
    this.leading,
    this.actions = const <Widget>[],
    this.centerTitle = true,
    this.automaticallyImplyLeading = true,
  });

  final Widget title;
  final Widget? leading;
  final List<Widget> actions;
  final bool centerTitle;
  final bool automaticallyImplyLeading;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final canPop = Navigator.of(context).canPop();
    final effectiveLeading =
        leading ??
        (automaticallyImplyLeading && canPop
            ? IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 20,
                  color: scheme.onSurface,
                ),
              )
            : null);

    return AppBar(
      toolbarHeight: 60,
      backgroundColor: isDark
          ? SaicSurfaceColors.darkPage
          : SaicSurfaceColors.lightPage,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      title: DefaultTextStyle.merge(
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: scheme.onSurface,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        child: title,
      ),
      leading: effectiveLeading,
      actions: actions,
      centerTitle: actions.isEmpty ? centerTitle : false,
      automaticallyImplyLeading: automaticallyImplyLeading,
      systemOverlayStyle:
          (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
    );
  }
}

abstract final class SaicScrollMotion {
  static final ValueNotifier<double> progress = ValueNotifier<double>(0);
  static final Map<Object, double> _progressByScope = <Object, double>{};
  static final List<Object> _scopeStack = <Object>[];
  static Object? _baseScope;
  static Object? _activeScope;

  static void _publishProgress(double next) {
    if (progress.value == next) return;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final active = _activeScope;
        final current = active == null
            ? 0.0
            : (_progressByScope[active] ?? 0.0).clamp(0.0, 1.0);
        if (progress.value != current) {
          progress.value = current;
        }
      });
    } else {
      progress.value = next;
    }
  }

  /// Switches the active tab/shell scroll scope so scrolling one tab does not
  /// leak its header progress into another.
  static void setScope(Object scope, {double? initialProgress}) {
    _baseScope = scope;
    _activeScope = scope;
    final next = (initialProgress ?? _progressByScope[scope] ?? 0.0).clamp(
      0.0,
      1.0,
    );
    _progressByScope[scope] = next;
    _publishProgress(next);
  }

  /// Pushes an isolated scroll scope for a nested route so it starts at 0.0
  /// and cannot mutate the parent tab's stored scroll progress.
  static void pushScope(Object scope) {
    if (!_scopeStack.contains(scope)) {
      _scopeStack.add(scope);
    }
    _activeScope = scope;
    _progressByScope[scope] = 0.0;
    _publishProgress(0.0);
  }

  /// Pops a nested route's scroll scope and restores the parent scope's
  /// previous scroll progress.
  static void popScope(Object scope) {
    _scopeStack.remove(scope);
    _progressByScope.remove(scope);
    _activeScope = _scopeStack.isNotEmpty ? _scopeStack.last : _baseScope;
    final next = _activeScope == null
        ? 0.0
        : (_progressByScope[_activeScope!] ?? 0.0).clamp(0.0, 1.0);
    _publishProgress(next);
  }

  /// Resets the current scroll progress to 0 (and clears the active scope's
  /// stored value if one is set).
  static void reset() {
    if (_activeScope != null) {
      _progressByScope[_activeScope!] = 0.0;
    }
    _publishProgress(0.0);
  }

  /// Directly syncs scroll progress from a known pixel offset (e.g., when
  /// restoring a tab's existing [ScrollPosition]).
  static void syncPixels(double pixels, {bool disableMotion = false}) {
    final next = disableMotion ? 0.0 : (pixels / 180).clamp(0.0, 1.0);
    if (_activeScope != null) {
      _progressByScope[_activeScope!] = next;
    }
    if ((progress.value - next).abs() > .012 ||
        (next == 0 && progress.value != 0)) {
      progress.value = next;
    }
  }

  static bool handle(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final context = notification.context;
    final disableMotion =
        context != null &&
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    syncPixels(notification.metrics.pixels, disableMotion: disableMotion);
    return false;
  }
}

class SaicHeaderVectorPainter extends CustomPainter {
  const SaicHeaderVectorPainter({
    this.compact = false,
    this.progress = 0,
    this.dark = false,
    required this.surfaceColor,
    this.pose,
    this.showSurfaceNotch = true,
    this.useGreenDarkPalette = false,
  });

  final bool compact;
  final double progress;
  final bool dark;
  final Color surfaceColor;
  final SaicVectorPose? pose;
  final bool showSurfaceNotch;
  final bool useGreenDarkPalette;

  SaicVectorPose get _resolvedPose =>
      pose ??
      (compact ? SaicVectorPose.portalCompact : SaicVectorPose.portalExpanded);

  @override
  void paint(Canvas canvas, Size size) {
    SaicVectorScenePainter(
      pose: _resolvedPose,
      dark: dark,
      surfaceColor: surfaceColor,
      progress: progress,
      showSurfaceNotch: showSurfaceNotch,
      useGreenDarkPalette: useGreenDarkPalette,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(covariant SaicHeaderVectorPainter oldDelegate) =>
      compact != oldDelegate.compact ||
      progress != oldDelegate.progress ||
      dark != oldDelegate.dark ||
      surfaceColor != oldDelegate.surfaceColor ||
      pose != oldDelegate.pose ||
      showSurfaceNotch != oldDelegate.showSurfaceNotch ||
      useGreenDarkPalette != oldDelegate.useGreenDarkPalette;
}

class SaicLayeredBody extends StatelessWidget {
  const SaicLayeredBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: SaicScrollMotion.progress,
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        removeBottom: true,
        child: child,
      ),
      builder: (context, progress, body) {
        final overlap = 30.0 + progress * 18;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: -overlap,
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                key: const ValueKey<String>('saic-layered-surface'),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? SaicSurfaceColors.darkPage
                      : SaicSurfaceColors.lightPage,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(26),
                  ),
                ),
              ),
            ),
            body!,
          ],
        );
      },
    );
  }
}

class _HeaderAvatar extends StatelessWidget {
  const _HeaderAvatar({
    required this.avatarUrl,
    required this.initials,
    required this.textColor,
  });

  final String? avatarUrl;
  final String initials;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final trimmed = avatarUrl?.trim() ?? '';
    final fallback = Text(
      initials,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(fontWeight: FontWeight.w800, color: textColor),
    );
    if (trimmed.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        trimmed,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Center(child: fallback),
      ),
    );
  }
}

class _CircleHeaderButton extends StatelessWidget {
  const _CircleHeaderButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isDark ? SaicSurfaceColors.darkContent : Colors.white,
        shape: CircleBorder(
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.8)),
        ),
        elevation: isDark ? 0 : 1,
        shadowColor: SaicPalette.skyPrimary.withValues(alpha: .10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(width: 40, height: 40, child: Center(child: child)),
        ),
      ),
    );
  }
}
