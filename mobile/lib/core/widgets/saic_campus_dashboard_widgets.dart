import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../motion/saic_motion_widgets.dart';
import 'saic_brand_logo.dart';
import 'saic_entrance.dart';
import 'saic_glass_widgets.dart';

/// Descriptor for a single quick-action tile in [SaicCampusHeroHeader] or
/// [showSaicDashboardMoreSheet].
class SaicDashboardQuickItem {
  const SaicDashboardQuickItem({
    required this.tile,
    required this.label,
    required this.onTap,
  });

  final SaicPastelIconTile tile;
  final String label;
  final VoidCallback onTap;
}

/// Shared, responsive Campus Hero Header used by both Student and Teacher
/// dashboards so both roles share the exact same Sky-Blue + Illustrated SAIC
/// Building header, frosted notification bell, greeting, info pills, and
/// embedded floating glass quick-action grid.
class SaicCampusHeroHeader extends StatelessWidget {
  const SaicCampusHeroHeader({
    super.key,
    required this.greeting,
    required this.fullName,
    required this.pills,
    required this.quickActions,
    required this.unreadCount,
    required this.notificationsTooltip,
    required this.onNotificationsPressed,
    required this.horizontalPadding,
    this.isVerified = true,
    this.tagline,
    this.fallbackName = 'User',
    this.buildingAssetPath = 'assets/images/saic_campus_building.jpg',
  });

  final String greeting;
  final String fullName;
  final String fallbackName;
  final List<String> pills;
  final String? tagline;
  final List<SaicDashboardQuickItem> quickActions;
  final int unreadCount;
  final String notificationsTooltip;
  final VoidCallback onNotificationsPressed;
  final double horizontalPadding;
  final bool isVerified;
  final String buildingAssetPath;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark
        ? SaicSurfaceColors.darkPage
        : SaicSurfaceColors.lightPage;
    final visiblePills = pills.where((p) => p.trim().isNotEmpty).toList();

    return Stack(
      children: [
        Positioned.fill(
          child: _SkyCampusHeroBackground(
            pageBg: pageBg,
            isDark: isDark,
            buildingAssetPath: buildingAssetPath,
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              SaicSpacing.sm,
              horizontalPadding,
              SaicSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Brand Row + Frosted Notification Bell
                Row(
                  children: [
                    const SaicBrandLogo(size: 38, borderRadius: 11),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'SAIC Institute of\nManagement & Technology',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          height: 1.2,
                          shadows: [
                            Shadow(
                              color: Colors.black26,
                              blurRadius: 6,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _FrostedNotificationButton(
                      count: unreadCount,
                      tooltip: notificationsTooltip,
                      onTap: onNotificationsPressed,
                    ),
                  ],
                ),
                const SizedBox(height: SaicSpacing.lg),

                // Greeting + Verified Name + Frosted Pills + Tagline
                Text(
                  greeting,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.90),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        fullName.isNotEmpty ? fullName : fallbackName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    if (isVerified) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: SaicPalette.skyPrimary,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white,
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
                if (visiblePills.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final pillText in visiblePills)
                        _FrostedInfoPill(text: pillText),
                    ],
                  ),
                ],
                if (tagline != null && tagline!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    tagline!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: SaicSpacing.lg),

                // Responsive Floating Glass Quick-Action Grid
                SaicEntrance(
                  index: 0,
                  child: SaicGlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SaicSpacing.sm,
                      vertical: SaicSpacing.md,
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 620 &&
                                quickActions.length >= 6
                            ? 6
                            : constraints.maxWidth < 250
                            ? 2
                            : 3;
                        final itemWidth =
                            (constraints.maxWidth -
                                SaicSpacing.xs * (columns - 1)) /
                            columns;
                        return Wrap(
                          spacing: SaicSpacing.xs,
                          runSpacing: SaicSpacing.md,
                          children: [
                            for (final action in quickActions)
                              SizedBox(
                                width: itemWidth,
                                child: _DashboardQuickTile(
                                  tile: action.tile,
                                  label: action.label,
                                  onTap: action.onTap,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Reusable bottom sheet for overflow quick-action modules ("More").
void showSaicDashboardMoreSheet({
  required BuildContext context,
  required String title,
  required List<SaicDashboardQuickItem> items,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: isDark
        ? SaicSurfaceColors.darkContent
        : SaicSurfaceColors.lightContent,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SaicSpacing.md,
          0,
          SaicSpacing.md,
          SaicSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: SaicSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth < 250 ? 2 : 3;
                final itemWidth =
                    (constraints.maxWidth - SaicSpacing.xs * (columns - 1)) /
                    columns;
                return Wrap(
                  spacing: SaicSpacing.xs,
                  runSpacing: SaicSpacing.md,
                  children: [
                    for (final item in items)
                      SizedBox(
                        width: itemWidth,
                        child: _DashboardQuickTile(
                          tile: item.tile,
                          label: item.label,
                          onTap: () {
                            Navigator.of(sheetCtx).pop();
                            item.onTap();
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _SkyCampusHeroBackground extends StatelessWidget {
  const _SkyCampusHeroBackground({
    required this.pageBg,
    required this.isDark,
    required this.buildingAssetPath,
  });

  final Color pageBg;
  final bool isDark;
  final String buildingAssetPath;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF0A2447), Color(0xFF0E376B)]
                  : const [Color(0xFF0A6BE0), Color(0xFF42A8F5)],
            ),
          ),
        ),
        Positioned.fill(
          child: Align(
            alignment: Alignment.topRight,
            child: FractionallySizedBox(
              widthFactor: 0.85,
              heightFactor: 1.0,
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: [0.0, 0.35, 1.0],
                  colors: [
                    Colors.transparent,
                    Colors.white70,
                    Colors.white,
                  ],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: Opacity(
                  opacity: isDark ? 0.42 : 0.90,
                  child: Image.asset(
                    buildingAssetPath,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0.25, -0.2),
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: const [0.0, 0.55, 1.0],
              colors: [
                (isDark ? const Color(0xFF0A2447) : const Color(0xFF0B6DE3))
                    .withValues(alpha: 0.72),
                (isDark ? const Color(0xFF0A2447) : const Color(0xFF0B6DE3))
                    .withValues(alpha: 0.25),
                Colors.transparent,
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 110,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.55, 1.0],
                colors: [
                  pageBg.withValues(alpha: 0.0),
                  pageBg.withValues(alpha: 0.72),
                  pageBg,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FrostedNotificationButton extends StatelessWidget {
  const _FrostedNotificationButton({
    required this.count,
    required this.tooltip,
    required this.onTap,
  });

  final int count;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      value: count > 0 ? '$count' : null,
      child: Tooltip(
        message: tooltip,
        child: ClipOval(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Material(
              color: Colors.white.withValues(alpha: 0.22),
              shape: CircleBorder(
                side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
              ),
              child: InkWell(
                onTap: onTap,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Center(
                    child: SaicAnimatedBadge(
                      count: count,
                      child: const Icon(
                        Icons.notifications_none_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FrostedInfoPill extends StatelessWidget {
  const _FrostedInfoPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(SaicRadius.pill),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(SaicRadius.pill),
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardQuickTile extends StatelessWidget {
  const _DashboardQuickTile({
    required this.tile,
    required this.label,
    required this.onTap,
  });

  final SaicPastelIconTile tile;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SaicPressable(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SaicRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              tile,
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
