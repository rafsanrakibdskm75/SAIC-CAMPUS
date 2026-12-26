import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../motion/saic_motion_widgets.dart';

class SaicSurfaceCard extends StatelessWidget {
  const SaicSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(SaicSpacing.md),
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    final rawCard = Card(
      clipBehavior: Clip.antiAlias,
      child: onTap != null ? InkWell(onTap: onTap, child: content) : content,
    );
    final card = onTap != null ? SaicPressable(child: rawCard) : rawCard;
    if (semanticLabel != null || onTap != null) {
      return Semantics(
        button: onTap != null,
        label: semanticLabel,
        child: card,
      );
    }
    return card;
  }
}

/// Soft-mint rounded-square icon badge matching the SAIC institutional style.
class SaicIconBadge extends StatelessWidget {
  const SaicIconBadge({
    super.key,
    required this.icon,
    this.size = 44,
    this.iconSize = 22,
    this.tone,
  });

  final IconData icon;
  final double size;
  final double iconSize;
  final SaicTone? tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final toneColors = tone != null
        ? SaicSemanticColors.resolve(context, tone!)
        : null;
    final bg = toneColors?.background ?? scheme.primaryContainer;
    final fg = toneColors?.foreground ?? scheme.primary;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SaicRadius.md),
      ),
      child: Icon(icon, size: iconSize, color: fg),
    );
  }
}

class SaicSectionHeader extends StatelessWidget {
  const SaicSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.pillAction = false,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool pillAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final heading = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 4,
          height: 18,
          margin: const EdgeInsets.only(top: SaicSpacing.xxs),
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(SaicRadius.pill),
          ),
        ),
        const SizedBox(width: SaicSpacing.xs),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
            ),
          ),
        ),
      ],
    );
    if (actionLabel == null || onAction == null) return heading;
    final action = pillAction
        ? Material(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(SaicRadius.pill),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SaicSpacing.sm,
                  vertical: SaicSpacing.xs,
                ),
                child: Text(
                  actionLabel!,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          )
        : TextButton(onPressed: onAction, child: Text(actionLabel!));
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 380 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: SaicSpacing.xs),
              action,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            const SizedBox(width: SaicSpacing.sm),
            Flexible(child: action),
          ],
        );
      },
    );
  }
}

class SaicStatusChip extends StatelessWidget {
  const SaicStatusChip({
    super.key,
    required this.label,
    this.tone = SaicTone.neutral,
    this.icon,
  });

  final String label;
  final SaicTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = SaicSemanticColors.resolve(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(SaicRadius.pill),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: colors.foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A detail heading that moves its trailing content below long titles.
class SaicDetailHeading extends StatelessWidget {
  const SaicDetailHeading({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.tone,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final SaicTone? tone;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (subtitle != null)
          Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final stacked = constraints.maxWidth < 340 * scale;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SaicIconBadge(icon: icon, size: 40, iconSize: 20, tone: tone),
                const SizedBox(width: SaicSpacing.sm),
                Expanded(child: text),
                if (trailing != null && !stacked) ...[
                  const SizedBox(width: SaicSpacing.xs),
                  Flexible(child: trailing!),
                ],
              ],
            ),
            if (trailing != null && stacked) ...[
              const SizedBox(height: SaicSpacing.xs),
              trailing!,
            ],
          ],
        );
      },
    );
  }
}

/// Overlapping or header-integrated hero identity card.
class SaicHeroIdentityCard extends StatelessWidget {
  const SaicHeroIdentityCard({
    super.key,
    required this.greeting,
    required this.fullName,
    required this.badgeLabel,
    this.verified = true,
    this.avatarUrl,
    this.avatarTooltip,
    this.embeddedInHeader = false,
    this.leftIcon,
    this.leftCaption,
    this.leftValue,
    this.rightIcon,
    this.rightTitle,
    this.rightSubtitle,
    this.footerWidget,
    this.onAvatarTap,
  });

  final String greeting;
  final String fullName;
  final String badgeLabel;
  final bool verified;
  final String? avatarUrl;
  final String? avatarTooltip;
  final bool embeddedInHeader;
  final IconData? leftIcon;
  final String? leftCaption;
  final String? leftValue;
  final IconData? rightIcon;
  final String? rightTitle;
  final String? rightSubtitle;
  final Widget? footerWidget;
  final VoidCallback? onAvatarTap;

  String get _initials {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) return 'SC';
    final parts = trimmed
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _buildAvatar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final trimmedUrl = avatarUrl?.trim() ?? '';
    final fallback = Text(
      _initials,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        color: scheme.onPrimaryContainer,
        fontWeight: FontWeight.w800,
      ),
    );

    final avatarCore = Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.primaryContainer,
        border: Border.all(
          color: scheme.primary.withValues(alpha: .22),
          width: 2.5,
        ),
      ),
      alignment: Alignment.center,
      child: trimmedUrl.isEmpty
          ? fallback
          : ClipOval(
              child: Image.network(
                trimmedUrl,
                width: 63,
                height: 63,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(child: fallback),
              ),
            ),
    );

    final badgedAvatar = Stack(
      clipBehavior: Clip.none,
      children: [
        avatarCore,
        if (verified)
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: scheme.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.verified_rounded,
                size: 20,
                color: scheme.primary,
              ),
            ),
          ),
      ],
    );

    if (onAvatarTap == null) return badgedAvatar;

    final tappable = Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onAvatarTap,
        customBorder: const CircleBorder(),
        child: Padding(padding: const EdgeInsets.all(2), child: badgedAvatar),
      ),
    );

    final tooltipLabel = avatarTooltip;
    if (tooltipLabel != null && tooltipLabel.isNotEmpty) {
      return Semantics(
        button: true,
        label: tooltipLabel,
        child: Tooltip(message: tooltipLabel, child: tappable),
      );
    }
    return Semantics(button: true, child: tappable);
  }

  Widget _buildLeftMeta(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leftIcon != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(leftIcon, size: 20, color: scheme.primary),
          ),
          const SizedBox(width: SaicSpacing.xs),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leftCaption != null)
                Text(
                  leftCaption!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              Text(
                leftValue!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRightMeta(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rightIcon != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(rightIcon, size: 22, color: scheme.primary),
          ),
          const SizedBox(width: SaicSpacing.xs),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                rightTitle!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (rightSubtitle != null && rightSubtitle!.isNotEmpty)
                Text(
                  rightSubtitle!,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasLeft = leftValue != null && leftValue!.isNotEmpty;
    final hasRight = rightTitle != null && rightTitle!.isNotEmpty;
    final hasMetadataRow = hasLeft || hasRight;

    return Card(
      color: embeddedInHeader
          ? (isDark
                ? SaicSurfaceColors.darkContent
                : SaicSurfaceColors.lightContent)
          : null,
      elevation: embeddedInHeader ? (isDark ? 0 : 3) : 4,
      shadowColor: Colors.black.withValues(
        alpha: isDark ? .28 : (embeddedInHeader ? .16 : .08),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SaicRadius.hero),
        side: BorderSide(
          color: embeddedInHeader && !isDark
              ? Colors.white.withValues(alpha: .72)
              : scheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(SaicSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildAvatar(context),
                  const SizedBox(width: SaicSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          greeting,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          fullName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                        SaicStatusChip(
                          label: badgeLabel,
                          tone: SaicTone.info,
                          icon: Icons.check_circle_rounded,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (hasMetadataRow || footerWidget != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: SaicSpacing.sm),
                child: Divider(height: 1, color: scheme.outlineVariant),
              ),
              if (footerWidget != null)
                footerWidget!
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final scale =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    final shouldStack =
                        hasLeft &&
                        hasRight &&
                        constraints.maxWidth < 290 * scale;
                    if (shouldStack) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildLeftMeta(context),
                          const SizedBox(height: SaicSpacing.xs),
                          _buildRightMeta(context),
                        ],
                      );
                    }
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (hasLeft)
                            Expanded(flex: 5, child: _buildLeftMeta(context)),
                          if (hasLeft && hasRight) ...[
                            const SizedBox(width: SaicSpacing.xs),
                            Container(width: 1, color: scheme.outlineVariant),
                            const SizedBox(width: SaicSpacing.sm),
                          ],
                          if (hasRight)
                            Expanded(flex: 6, child: _buildRightMeta(context)),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 2-column quick navigation tile featuring a deep-navy wavy top header with
/// a crisp white icon and a clean white lower label area matching the SAIC
/// CAMPUS redesign.
class SaicQuickActionTile extends StatelessWidget {
  const SaicQuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardSurface = isDark
        ? SaicSurfaceColors.darkContent
        : SaicSurfaceColors.lightContent;

    return SaicSurfaceCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      semanticLabel: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 112),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
          SizedBox(
            height: 58,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _QuickTileWavePainter(
                      primaryColor: isDark
                          ? SaicPalette.darkHeader
                          : SaicPalette.brandNavyDark,
                      waveHighlightColor: isDark
                          ? SaicPalette.darkVector
                          : SaicPalette.brandNavyWave,
                      surfaceColor: cardSurface,
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 13,
                  child: Icon(icon, size: 22, color: Colors.white),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _QuickTileWavePainter extends CustomPainter {
  const _QuickTileWavePainter({
    required this.primaryColor,
    required this.waveHighlightColor,
    required this.surfaceColor,
  });

  final Color primaryColor;
  final Color waveHighlightColor;
  final Color surfaceColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Base deep-navy fill
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = primaryColor);

    // Mid-navy organic ribbon wave sweeping across right-to-left
    final ribbonPath = Path()
      ..moveTo(0, h * 0.72)
      ..cubicTo(w * 0.34, h * 0.88, w * 0.56, h * 0.24, w, h * 0.42)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      ribbonPath,
      Paint()..color = waveHighlightColor.withValues(alpha: 0.72),
    );

    // Smooth white/surface S-wave carving out the lower edge
    final cutoutPath = Path()
      ..moveTo(0, h * 0.82)
      ..cubicTo(w * 0.36, h * 1.02, w * 0.60, h * 0.36, w, h * 0.62)
      ..lineTo(w, h + 1)
      ..lineTo(0, h + 1)
      ..close();
    canvas.drawPath(cutoutPath, Paint()..color = surfaceColor);
  }

  @override
  bool shouldRepaint(covariant _QuickTileWavePainter oldDelegate) =>
      primaryColor != oldDelegate.primaryColor ||
      waveHighlightColor != oldDelegate.waveHighlightColor ||
      surfaceColor != oldDelegate.surfaceColor;
}

/// Featured solid deep-green highlight card matching the reference "Today's
/// Schedule" card with an inset white time tile and circular white arrow button.
class SaicFeaturedScheduleCard extends StatelessWidget {
  const SaicFeaturedScheduleCard({
    super.key,
    required this.timeLabel,
    required this.dayLabel,
    required this.title,
    required this.roomLabel,
    required this.metaLabel,
    this.icon = Icons.laptop_mac_rounded,
    this.onTap,
  });

  final String timeLabel;
  final String dayLabel;
  final String title;
  final String roomLabel;
  final String metaLabel;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark
        ? SaicPalette.darkHeader
        : SaicPalette.brandGreenDark;
    final accentColor = isDark
        ? SaicPalette.darkHeader
        : SaicPalette.brandGreenDark;

    final body = Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(SaicRadius.xl),
        boxShadow: [
          BoxShadow(
            color: cardColor.withValues(alpha: .22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(SaicRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(SaicSpacing.sm),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Container(
                    width: 86,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(SaicRadius.lg),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 24, color: accentColor),
                        const SizedBox(height: 6),
                        Text(
                          timeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: SaicPalette.charcoal,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dayLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: SaicPalette.neutralGray),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SaicSpacing.sm),
                  Container(
                    width: 1,
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    color: Colors.white.withValues(alpha: .28),
                  ),
                  const SizedBox(width: SaicSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.meeting_room_outlined,
                              size: 14,
                              color: Colors.white.withValues(alpha: .86),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                roomLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: .88,
                                      ),
                                    ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 14,
                              color: Colors.white.withValues(alpha: .86),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                metaLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: .88,
                                      ),
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: SaicSpacing.xs),
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 18,
                        color: accentColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return onTap != null ? SaicPressable(child: body) : body;
  }
}

class SaicMetricTile extends StatelessWidget {
  const SaicMetricTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.subtitle,
    this.progress,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;

  /// Optional normalized progress value from 0 to 1.
  final double? progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SaicSurfaceCard(
      onTap: onTap,
      semanticLabel: '$label: $value${subtitle != null ? ', $subtitle' : ''}',
      padding: const EdgeInsets.all(SaicSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(width: SaicSpacing.xs),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: SaicSpacing.xs),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (progress != null) ...[
            const SizedBox(height: SaicSpacing.xs),
            SaicAnimatedProgressBar(
              value: progress!,
              minHeight: 4,
              backgroundColor: scheme.primaryContainer,
              color: scheme.primary,
              semanticsLabel: label,
              semanticsValue: value,
            ),
          ],
        ],
      ),
    );
  }
}
