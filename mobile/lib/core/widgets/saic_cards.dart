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
    this.onShareTap,
    this.shareTooltip,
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
  final VoidCallback? onShareTap;
  final String? shareTooltip;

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

    if (onAvatarTap == null) return avatarCore;

    final tappable = Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onAvatarTap,
        customBorder: const CircleBorder(),
        child: Padding(padding: const EdgeInsets.all(2), child: avatarCore),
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

    final cardRadius = BorderRadius.circular(SaicRadius.hero);
    final innerContent = Padding(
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
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              greeting,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                          if (onShareTap != null)
                            Tooltip(
                              message: shareTooltip ?? 'Digital ID',
                              child: InkResponse(
                                onTap: onShareTap,
                                radius: 18,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 6),
                                  child: Icon(
                                    Icons.ios_share_rounded,
                                    size: 19,
                                    color: isDark
                                        ? scheme.onSurfaceVariant
                                        : SaicPalette.brandNavyDark,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fullName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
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
              child: Divider(
                height: 1,
                color: embeddedInHeader && !isDark
                    ? const Color(0xFFD5E2F4)
                    : scheme.outlineVariant,
              ),
            ),
            if (footerWidget != null)
              footerWidget!
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  final shouldStack =
                      hasLeft && hasRight && constraints.maxWidth < 290 * scale;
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
                          Container(
                            width: 1,
                            color: embeddedInHeader && !isDark
                                ? const Color(0xFFD5E2F4)
                                : scheme.outlineVariant,
                          ),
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
    );

    if (embeddedInHeader) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: cardRadius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF1A2940), Color(0xFF132033)]
                : const [
                    Color(0xFFFAFDFE),
                    Color(0xFFEEF5FE),
                    Color(0xFFE3EEFD),
                  ],
          ),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.92),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.34)
                  : const Color(0xFF0A2247).withValues(alpha: 0.18),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: cardRadius,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _HeroGlassWavePainter(isDark: isDark),
                  ),
                ),
              ),
              innerContent,
            ],
          ),
        ),
      );
    }

    return Card(
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: isDark ? .28 : .08),
      shape: RoundedRectangleBorder(
        borderRadius: cardRadius,
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: innerContent,
    );
  }
}

class _HeroGlassWavePainter extends CustomPainter {
  const _HeroGlassWavePainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final wave1 = Path()
      ..moveTo(w * 0.42, h)
      ..cubicTo(w * 0.56, h * 0.56, w * 0.78, h * 0.28, w, h * 0.22)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      wave1,
      Paint()
        ..color = isDark
            ? const Color(0xFF2B4C7E).withValues(alpha: 0.20)
            : const Color(0xFFBDD6FA).withValues(alpha: 0.42),
    );

    final wave2 = Path()
      ..moveTo(w * 0.58, h)
      ..cubicTo(w * 0.72, h * 0.70, w * 0.86, h * 0.48, w, h * 0.46)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      wave2,
      Paint()
        ..color = isDark
            ? const Color(0xFF3E6BB0).withValues(alpha: 0.16)
            : const Color(0xFF9AC0F8).withValues(alpha: 0.34),
    );

    final bottomGlow = Path()
      ..moveTo(0, h * 0.86)
      ..cubicTo(w * 0.18, h * 0.76, w * 0.34, h * 0.92, w * 0.46, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      bottomGlow,
      Paint()
        ..color = isDark
            ? const Color(0xFF274570).withValues(alpha: 0.18)
            : const Color(0xFFC5DCFA).withValues(alpha: 0.36),
    );
  }

  @override
  bool shouldRepaint(covariant _HeroGlassWavePainter oldDelegate) =>
      isDark != oldDelegate.isDark;
}

/// Visual 3D folder themes for Student Home Quick Navigation tiles.
enum SaicFolderStyle {
  routineTeal,
  attendanceSilver,
  assignmentsSky,
  resultsCoral,
  examsPeriwinkle,
  teachersLavender,
}

/// 2-column quick navigation tile.
/// When [folderStyle] is provided, renders the soft pastel 3D folder style;
/// otherwise renders the deep-navy wave tile.
class SaicQuickActionTile extends StatelessWidget {
  const SaicQuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.folderStyle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final SaicFolderStyle? folderStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (folderStyle != null) {
      final cardBg = _folderCardBg(folderStyle!, isDark);
      final borderColor = isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.white.withValues(alpha: 0.95);
      final radius = BorderRadius.circular(22);

      return Semantics(
        button: true,
        label: label,
        child: SaicPressable(
          child: Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: radius,
              border: Border.all(color: borderColor, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.28)
                      : const Color(0xFF1A3A6B).withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        height: 78,
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: _Saic3DFolderGraphic(
                            style: folderStyle!,
                            icon: icon,
                            isDark: isDark,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? scheme.onSurface
                              : SaicPalette.brandNavyDark,
                          height: 1.2,
                          letterSpacing: -0.15,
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

  static Color _folderCardBg(SaicFolderStyle style, bool isDark) {
    if (isDark) {
      return switch (style) {
        SaicFolderStyle.routineTeal => const Color(0xFF15252A),
        SaicFolderStyle.attendanceSilver => const Color(0xFF192230),
        SaicFolderStyle.assignmentsSky => const Color(0xFF152236),
        SaicFolderStyle.resultsCoral => const Color(0xFF281E24),
        SaicFolderStyle.examsPeriwinkle => const Color(0xFF162338),
        SaicFolderStyle.teachersLavender => const Color(0xFF1E1D33),
      };
    }
    return switch (style) {
      SaicFolderStyle.routineTeal => const Color(0xFFF3F8F8),
      SaicFolderStyle.attendanceSilver => const Color(0xFFF6F8FC),
      SaicFolderStyle.assignmentsSky => const Color(0xFFF3F7FE),
      SaicFolderStyle.resultsCoral => const Color(0xFFFEF6F4),
      SaicFolderStyle.examsPeriwinkle => const Color(0xFFF3F7FE),
      SaicFolderStyle.teachersLavender => const Color(0xFFF6F4FE),
    };
  }
}

class _Saic3DFolderGraphic extends StatelessWidget {
  const _Saic3DFolderGraphic({
    required this.style,
    required this.icon,
    required this.isDark,
  });

  final SaicFolderStyle style;
  final IconData icon;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 118,
      height: 82,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _Folder3DPainter(style: style, isDark: isDark),
              ),
            ),
          ),
          if (style == SaicFolderStyle.assignmentsSky)
            Positioned(
              top: 34,
              child: Icon(
                Icons.cloud_outlined,
                size: 28,
                color: isDark
                    ? const Color(0xFF9AC5FA)
                    : const Color(0xFF5A98E6),
              ),
            )
          else if (style == SaicFolderStyle.examsPeriwinkle)
            Positioned(
              top: 35,
              child: Icon(
                Icons.calendar_month_outlined,
                size: 26,
                color: isDark
                    ? const Color(0xFF9DC3F8)
                    : const Color(0xFF5B8FD9),
              ),
            )
          else if (style == SaicFolderStyle.teachersLavender)
            Positioned(
              top: 34,
              child: Icon(
                Icons.groups_rounded,
                size: 28,
                color: isDark
                    ? const Color(0xFFB3A6F4)
                    : const Color(0xFF6B63B8),
              ),
            )
          else if (style == SaicFolderStyle.resultsCoral)
            Positioned(
              top: 36,
              child: Text(
                'A+',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  color: Colors.white.withValues(alpha: 0.92),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Folder3DPainter extends CustomPainter {
  const _Folder3DPainter({required this.style, required this.isDark});

  final SaicFolderStyle style;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final palette = _resolvePalette(style);

    // Soft ambient contact shadow beneath the folder
    final shadowRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.10, h * 0.80, w * 0.80, h * 0.15),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      shadowRect,
      Paint()
        ..color = palette.shadow.withValues(alpha: isDark ? 0.35 : 0.24)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    // Folder back plate with classic top-left tab
    final backPath = Path()
      ..moveTo(14, 10)
      ..lineTo(44, 10)
      ..quadraticBezierTo(51, 10, 55, 16)
      ..lineTo(58, 19)
      ..lineTo(w - 14, 19)
      ..quadraticBezierTo(w - 6, 19, w - 6, 27)
      ..lineTo(w - 6, h - 14)
      ..quadraticBezierTo(w - 6, h - 6, w - 14, h - 6)
      ..lineTo(14, h - 6)
      ..quadraticBezierTo(6, h - 6, 6, h - 14)
      ..lineTo(6, 18)
      ..quadraticBezierTo(6, 10, 14, 10)
      ..close();

    canvas.drawPath(
      backPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.backTop, palette.backBottom],
        ).createShader(Rect.fromLTWH(0, 8, w, h - 14)),
    );

    // Style-specific peeking sheets / cards behind front flap
    if (style == SaicFolderStyle.routineTeal) {
      _drawPeekingSheet(
        canvas,
        rect: const Rect.fromLTWH(16, 4, 46, 36),
        angle: -0.10,
        fill: const Color(0xFFF8FBFF),
        lineColor: const Color(0xFFD0DFEE),
      );
      _drawPeekingSheet(
        canvas,
        rect: const Rect.fromLTWH(56, 6, 46, 36),
        angle: 0.08,
        fill: const Color(0xFFFFFFFF),
        lineColor: const Color(0xFFD0DFEE),
      );
    } else if (style == SaicFolderStyle.resultsCoral) {
      _drawPeekingCard(
        canvas,
        rect: const Rect.fromLTWH(14, 14, 28, 28),
        angle: -0.14,
        color: const Color(0xFFFFCA58),
      );
      _drawPeekingCard(
        canvas,
        rect: const Rect.fromLTWH(74, 12, 28, 28),
        angle: 0.14,
        color: const Color(0xFFEA4D67),
      );
      _drawPeekingCard(
        canvas,
        rect: const Rect.fromLTWH(40, 5, 38, 34),
        angle: -0.02,
        color: const Color(0xFFFFFFFF),
      );
      // Small horizontal bar on center white card
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(49, 15, 20, 4),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0xFF9C4D3E).withValues(alpha: 0.55),
      );
    } else if (style == SaicFolderStyle.assignmentsSky) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(14, 15, w - 28, 22),
          const Radius.circular(6),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.88),
      );
    }

    // Front flap
    final flapRect = Rect.fromLTWH(6, 24, w - 12, h - 30);
    final flapRRect = RRect.fromRectAndRadius(
      flapRect,
      const Radius.circular(13),
    );
    canvas.drawRRect(
      flapRRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.frontTop, palette.frontBottom],
        ).createShader(flapRect),
    );

    // Subtle top specular highlight on the front flap
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(8, 25, w - 16, 4),
        const Radius.circular(4),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.36),
    );

    // Subtle glossy rim stroke
    canvas.drawRRect(
      flapRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = Colors.white.withValues(alpha: isDark ? 0.18 : 0.65),
    );

    // Extra micro-details matching mockup 1
    if (style == SaicFolderStyle.routineTeal) {
      // Bottom-left tiny circular indicators + bottom-right pill bar
      canvas.drawCircle(
        Offset(22, h - 18),
        6,
        Paint()..color = Colors.white.withValues(alpha: 0.22),
      );
      canvas.drawCircle(
        Offset(36, h - 18),
        6,
        Paint()..color = Colors.white.withValues(alpha: 0.22),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w - 50, h - 24, 34, 12),
          const Radius.circular(6),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.22),
      );
    } else if (style == SaicFolderStyle.attendanceSilver) {
      // Vertical zipper track on left side of silver folder
      final trackX = 22.0;
      for (var y = 38.0; y <= h - 16; y += 5.5) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(trackX - 4, y, 8, 2.8),
            const Radius.circular(1.4),
          ),
          Paint()..color = const Color(0xFFB3BFD4),
        );
      }
      // Zipper pull circle
      canvas.drawCircle(
        Offset(trackX, 33),
        5.5,
        Paint()..color = const Color(0xFFD5DFEE),
      );
      canvas.drawCircle(
        Offset(trackX, 33),
        2.2,
        Paint()..color = const Color(0xFF7B8BA6),
      );
      // Bottom-right soft pill bar
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w - 54, h - 25, 38, 13),
          const Radius.circular(6.5),
        ),
        Paint()..color = const Color(0xFFE7EEF8),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w - 46, h - 20.5, 22, 4),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0xFF9AA9C2),
      );
    } else if (style == SaicFolderStyle.assignmentsSky ||
        style == SaicFolderStyle.examsPeriwinkle) {
      // Subtle horizontal pocket line near bottom
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(20, h - 15, w - 40, 2.5),
          const Radius.circular(2),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.45),
      );
    }
  }

  void _drawPeekingSheet(
    Canvas canvas, {
    required Rect rect,
    required double angle,
    required Color fill,
    required Color lineColor,
  }) {
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.rotate(angle);
    final local = Rect.fromCenter(
      center: Offset.zero,
      width: rect.width,
      height: rect.height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(local, const Radius.circular(6)),
      Paint()..color = fill,
    );
    final linePaint = Paint()..color = lineColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(local.left + 6, local.top + 8, local.width - 14, 3),
        const Radius.circular(1.5),
      ),
      linePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(local.left + 6, local.top + 15, local.width - 20, 3),
        const Radius.circular(1.5),
      ),
      linePaint,
    );
    canvas.restore();
  }

  void _drawPeekingCard(
    Canvas canvas, {
    required Rect rect,
    required double angle,
    required Color color,
  }) {
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.rotate(angle);
    final local = Rect.fromCenter(
      center: Offset.zero,
      width: rect.width,
      height: rect.height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(local, const Radius.circular(6)),
      Paint()..color = color,
    );
    canvas.restore();
  }

  _FolderPalette _resolvePalette(SaicFolderStyle style) {
    return switch (style) {
      SaicFolderStyle.routineTeal => const _FolderPalette(
        backTop: Color(0xFF3E6F63),
        backBottom: Color(0xFF2D554B),
        frontTop: Color(0xFF83BBA9),
        frontBottom: Color(0xFF3E7A6D),
        shadow: Color(0xFF2B6357),
      ),
      SaicFolderStyle.attendanceSilver => const _FolderPalette(
        backTop: Color(0xFFDFE6F2),
        backBottom: Color(0xFFC8D3E6),
        frontTop: Color(0xFFFAFCFF),
        frontBottom: Color(0xFFE5ECF7),
        shadow: Color(0xFF8DA0BE),
      ),
      SaicFolderStyle.assignmentsSky => const _FolderPalette(
        backTop: Color(0xFFA7CCF7),
        backBottom: Color(0xFF8DBDF4),
        frontTop: Color(0xFFDFEEFF),
        frontBottom: Color(0xFFBBD7FA),
        shadow: Color(0xFF5D92D4),
      ),
      SaicFolderStyle.resultsCoral => const _FolderPalette(
        backTop: Color(0xFFF69F7C),
        backBottom: Color(0xFFE47B56),
        frontTop: Color(0xFFFFB293),
        frontBottom: Color(0xFFF2825B),
        shadow: Color(0xFFD96440),
      ),
      SaicFolderStyle.examsPeriwinkle => const _FolderPalette(
        backTop: Color(0xFFADCEF8),
        backBottom: Color(0xFF93BEF4),
        frontTop: Color(0xFFE2EFFF),
        frontBottom: Color(0xFFC0DAFB),
        shadow: Color(0xFF6394D6),
      ),
      SaicFolderStyle.teachersLavender => const _FolderPalette(
        backTop: Color(0xFFC5BCF6),
        backBottom: Color(0xFFABA0EE),
        frontTop: Color(0xFFE7E2FD),
        frontBottom: Color(0xFFCBC2F8),
        shadow: Color(0xFF7B6FD4),
      ),
    };
  }

  @override
  bool shouldRepaint(covariant _Folder3DPainter oldDelegate) =>
      style != oldDelegate.style || isDark != oldDelegate.isDark;
}

class _FolderPalette {
  const _FolderPalette({
    required this.backTop,
    required this.backBottom,
    required this.frontTop,
    required this.frontBottom,
    required this.shadow,
  });

  final Color backTop;
  final Color backBottom;
  final Color frontTop;
  final Color frontBottom;
  final Color shadow;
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
