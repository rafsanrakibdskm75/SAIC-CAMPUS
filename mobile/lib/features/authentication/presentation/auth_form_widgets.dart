import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/widgets/saic_form_section.dart';
import 'college_id_picker.dart';

class AuthFormLayout extends StatelessWidget {
  const AuthFormLayout({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(SaicSpacing.lg),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: child,
          ),
        ),
      ),
    );
  }
}

class AuthPasswordField extends StatefulWidget {
  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TextField(
      controller: widget.controller,
      obscureText: !_visible,
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.hint,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: _visible ? l10n.authHidePassword : l10n.authShowPassword,
          onPressed: () => setState(() => _visible = !_visible),
          icon: Icon(
            _visible
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
        ),
      ),
    );
  }
}

class AuthCollegeIdField extends StatelessWidget {
  const AuthCollegeIdField({
    super.key,
    required this.file,
    required this.onPick,
    this.busy = false,
    this.showRequiredError = false,
  });

  final PickedCollegeIdFile? file;
  final VoidCallback onPick;
  final bool busy;
  final bool showRequiredError;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.authIdRequirements,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: SaicSpacing.sm),
        if (file != null) ...[
          Semantics(
            image: true,
            label: l10n.authImagePreview,
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(SaicRadius.md),
                child: Image.memory(
                  file!.bytes,
                  height: 144,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stack) =>
                      const Icon(Icons.image_not_supported_outlined),
                ),
              ),
            ),
          ),
          const SizedBox(height: SaicSpacing.xs),
          Text('${l10n.collegeIdAttachedLabel}: ${file!.filename}'),
          const SizedBox(height: SaicSpacing.sm),
        ],
        OutlinedButton.icon(
          onPressed: busy ? null : onPick,
          icon: const Icon(Icons.upload_file),
          label: Text(l10n.attachCollegeIdButton),
        ),
        if (showRequiredError && file == null) ...[
          const SizedBox(height: SaicSpacing.xs),
          SaicInlineFeedback(
            message: l10n.authIdRequired,
            tone: SaicTone.danger,
          ),
        ],
      ],
    );
  }
}

class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SaicPressable(
      enabled: !busy,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: SaicSpacing.xs),
                  Flexible(child: Text(l10n.authSubmitting)),
                ],
              )
            : Text(label),
      ),
    );
  }
}
