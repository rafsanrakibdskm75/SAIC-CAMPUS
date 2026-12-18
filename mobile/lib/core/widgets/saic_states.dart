import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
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
    return SaicSurfaceCard(
      padding: const EdgeInsets.all(SaicSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: scheme.onSurfaceVariant),
          const SizedBox(height: SaicSpacing.sm),
          if (badgeText != null) ...[
            SaicStatusChip(label: badgeText!, tone: SaicTone.info),
            const SizedBox(height: SaicSpacing.xs),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: SaicSpacing.xxs),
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
                Icon(Icons.error_outline, color: colors.foreground),
                const SizedBox(width: SaicSpacing.xs),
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
