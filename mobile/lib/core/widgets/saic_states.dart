import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../motion/saic_motion_widgets.dart';
import 'saic_cards.dart';

class SaicLoadingView extends StatelessWidget {
  const SaicLoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SaicSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (SaicMotion.isReduced(context))
              Icon(
                Icons.hourglass_empty,
                color: Theme.of(context).colorScheme.primary,
              )
            else
              CircularProgressIndicator(semanticsLabel: message),
            if (message != null) ...[
              const SizedBox(height: SaicSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SaicEmptyState extends StatelessWidget {
  const SaicEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.badgeText,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? badgeText;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SaicStaggeredEntrance(
      index: 0,
      child: SaicSurfaceCard(
        padding: const EdgeInsets.all(SaicSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SaicIconBadge(icon: icon, size: 56, iconSize: 28),
            const SizedBox(height: SaicSpacing.md),
            if (badgeText != null) ...[
              SaicStatusChip(label: badgeText!, tone: SaicTone.info),
              const SizedBox(height: SaicSpacing.xs),
            ],
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: SaicSpacing.xs),
            Text(
              description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: SaicSpacing.md),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class SaicErrorState extends StatelessWidget {
  const SaicErrorState({
    super.key,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = SaicSemanticColors.resolve(context, SaicTone.danger);
    return Card(
      color: colors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SaicRadius.md),
        side: BorderSide(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(SaicSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SaicIconBadge(
                  icon: Icons.error_outline,
                  size: 40,
                  iconSize: 20,
                  tone: SaicTone.danger,
                ),
                const SizedBox(width: SaicSpacing.sm),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: colors.foreground),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: SaicSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(retryLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Explicitly represents deferred/unimplemented backend academic modules without
/// fabricating fake schedules, attendance percentages, exams, or notices.
class SaicModuleUnavailableCard extends StatelessWidget {
  const SaicModuleUnavailableCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.phaseLabel,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final String phaseLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SaicSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(SaicSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(SaicRadius.sm),
            ),
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
          const SizedBox(width: SaicSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: SaicSpacing.xs),
                    SaicStatusChip(label: phaseLabel, tone: SaicTone.neutral),
                  ],
                ),
                const SizedBox(height: SaicSpacing.xxs),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Persistent offline/cached-data indicator banner reusing semantic warning tokens.
class SaicOfflineBanner extends StatelessWidget {
  const SaicOfflineBanner({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel,
  });

  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final colors = SaicSemanticColors.resolve(context, SaicTone.warning);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: SaicSpacing.sm,
        vertical: SaicSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(SaicRadius.md),
        border: Border.all(color: colors.border),
      ),
      child: Wrap(
        spacing: SaicSpacing.xs,
        runSpacing: SaicSpacing.xxs,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined, size: 18, color: colors.foreground),
              const SizedBox(width: SaicSpacing.xs),
              Flexible(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null && retryLabel != null)
            TextButton(
              onPressed: onRetry,
              child: Text(retryLabel!),
            ),
        ],
      ),
    );
  }
}

/// Lightweight shimmer-like placeholder skeleton that disables animation under
/// reduced-motion settings.
class SaicShimmerSkeleton extends StatefulWidget {
  const SaicShimmerSkeleton({
    super.key,
    this.itemCount = 3,
    this.itemHeight = 84,
  });

  final int itemCount;
  final double itemHeight;

  @override
  State<SaicShimmerSkeleton> createState() => _SaicShimmerSkeletonState();
}

class _SaicShimmerSkeletonState extends State<SaicShimmerSkeleton>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (SaicMotion.isReduced(context)) {
      _controller?.dispose();
      _controller = null;
    } else {
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      )..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.surfaceContainerHighest;
    final highlight = scheme.surfaceContainerLow;

    Widget buildItems(double t) {
      final fill = Color.lerp(base, highlight, t) ?? base;
      return Column(
        children: [
          for (var i = 0; i < widget.itemCount; i++) ...[
            Container(
              height: widget.itemHeight,
              width: double.infinity,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(SaicRadius.lg),
              ),
            ),
            if (i < widget.itemCount - 1)
              const SizedBox(height: SaicSpacing.sm),
          ],
        ],
      );
    }

    final controller = _controller;
    if (controller == null) return buildItems(0.0);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => buildItems(controller.value),
    );
  }
}
