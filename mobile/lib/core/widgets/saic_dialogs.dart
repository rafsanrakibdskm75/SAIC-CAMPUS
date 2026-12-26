import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

Future<bool> showSaicConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
}) async {
  final duration = SaicMotion.duration(context, SaicMotion.fast);
  final result = await showGeneralDialog<bool>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: cancelLabel,
    barrierColor: Colors.black.withValues(alpha: .42),
    transitionDuration: duration,
    pageBuilder: (dialogContext, _, _) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (SaicMotion.isReduced(context)) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: SaicMotion.standardCurve,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
  return result ?? false;
}
