import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

class SaicFormSection extends StatelessWidget {
  const SaicFormSection({
    super.key,
    required this.title,
    required this.child,
    this.description,
  });

  final String title;
  final String? description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: SaicSpacing.xxs),
          Text(
            description!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: SaicSpacing.sm),
        child,
      ],
    );
  }
}

class SaicInlineFeedback extends StatelessWidget {
  const SaicInlineFeedback({
    super.key,
    required this.message,
    this.tone = SaicTone.info,
  });

  final String message;
  final SaicTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = SaicSemanticColors.resolve(context, tone);
    final icon = switch (tone) {
      SaicTone.success => Icons.check_circle_outline,
      SaicTone.warning => Icons.warning_amber_outlined,
      SaicTone.danger => Icons.error_outline,
      _ => Icons.info_outline,
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(SaicSpacing.sm),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(SaicRadius.md),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: colors.foreground),
            const SizedBox(width: SaicSpacing.xs),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
