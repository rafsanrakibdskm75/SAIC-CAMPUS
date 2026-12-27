import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../motion/saic_motion_widgets.dart';

/// Frosted glassmorphic container used across the redesigned SAIC CAMPUS UI.
class SaicGlassCard extends StatelessWidget {
  const SaicGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.blurSigma = 14,
    this.backgroundColor,
    this.borderColor,
    this.onTap,
    this.boxShadow,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double blurSigma;
  final Color? backgroundColor;
  final Color? borderColor;
  final VoidCallback? onTap;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg =
        backgroundColor ??
        (isDark
            ? SaicSurfaceColors.darkContent.withValues(alpha: 0.88)
            : Colors.white.withValues(alpha: 0.90));
    final border =
        borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.95));
    final radius = BorderRadius.circular(borderRadius);

    Widget content = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: radius,
            border: Border.all(color: border, width: 1.2),
          ),
          child: Material(
            color: Colors.transparent,
            child: onTap != null
                ? InkWell(
                    onTap: onTap,
                    borderRadius: radius,
                    child: Padding(padding: padding, child: child),
                  )
                : Padding(padding: padding, child: child),
          ),
        ),
      ),
    );

    content = Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow:
            boxShadow ??
            [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.28)
                    : SaicPalette.skyPrimary.withValues(alpha: 0.08),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
      ),
      child: content,
    );

    return onTap != null ? SaicPressable(child: content) : content;
  }
}

/// Pastel square icon tile matching the reference's Quick Grid & List items.
class SaicPastelIconTile extends StatelessWidget {
  const SaicPastelIconTile({
    super.key,
    required this.icon,
    required this.color,
    this.backgroundColor,
    this.size = 44,
    this.iconSize = 22,
    this.borderRadius = 13,
  });

  final IconData icon;
  final Color color;
  final Color? backgroundColor;
  final double size;
  final double iconSize;
  final double borderRadius;

  factory SaicPastelIconTile.blue({
    Key? key,
    required IconData icon,
    double size = 44,
    double iconSize = 22,
  }) => SaicPastelIconTile(
    key: key,
    icon: icon,
    color: SaicPalette.skyPrimary,
    backgroundColor: SaicPalette.skySoft,
    size: size,
    iconSize: iconSize,
  );

  factory SaicPastelIconTile.emerald({
    Key? key,
    required IconData icon,
    double size = 44,
    double iconSize = 22,
  }) => SaicPastelIconTile(
    key: key,
    icon: icon,
    color: SaicPalette.emerald,
    backgroundColor: SaicPalette.emeraldSoft,
    size: size,
    iconSize: iconSize,
  );

  factory SaicPastelIconTile.violet({
    Key? key,
    required IconData icon,
    double size = 44,
    double iconSize = 22,
  }) => SaicPastelIconTile(
    key: key,
    icon: icon,
    color: SaicPalette.violet,
    backgroundColor: SaicPalette.violetSoft,
    size: size,
    iconSize: iconSize,
  );

  factory SaicPastelIconTile.amber({
    Key? key,
    required IconData icon,
    double size = 44,
    double iconSize = 22,
  }) => SaicPastelIconTile(
    key: key,
    icon: icon,
    color: SaicPalette.amberAccent,
    backgroundColor: SaicPalette.amberSoft,
    size: size,
    iconSize: iconSize,
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg =
        backgroundColor ??
        color.withValues(alpha: isDark ? 0.22 : 0.14);
    final effectiveBg = isDark ? color.withValues(alpha: 0.22) : bg;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: color),
    );
  }
}

/// Horizontal pill filter bar (`All`, `Academic`, `General`, etc.).
class SaicPillFilterBar extends StatelessWidget {
  const SaicPillFilterBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selectedIndex,
              label: labels[i],
              child: GestureDetector(
                onTap: () => onSelected(i),
                child: AnimatedContainer(
                  duration: SaicMotion.duration(context, SaicMotion.fast),
                  curve: SaicMotion.standardCurve,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: i == selectedIndex
                        ? scheme.primary
                        : (isDark
                              ? SaicSurfaceColors.darkContent
                              : Colors.white),
                    borderRadius: BorderRadius.circular(SaicRadius.pill),
                    border: Border.all(
                      color: i == selectedIndex
                          ? scheme.primary
                          : scheme.outlineVariant,
                    ),
                    boxShadow: i == selectedIndex
                        ? [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.24),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: i == selectedIndex
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: i == selectedIndex
                          ? Colors.white
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
