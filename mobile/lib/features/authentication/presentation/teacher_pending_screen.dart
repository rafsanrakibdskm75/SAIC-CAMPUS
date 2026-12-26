import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../l10n/app_localizations.dart';
import '../../authentication/application/auth_bloc.dart';
import 'auth_form_widgets.dart';

/// Shown to a teacher whose account is not yet VERIFIED — for example, a
/// teacher whose invitation link has not been accepted yet (INCOMPLETE status).
///
/// This screen does NOT call GET /verification/status, which is a student-only
/// endpoint that returns 404 for accounts without a student profile.
class TeacherPendingScreen extends StatelessWidget {
  const TeacherPendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = context.watch<AuthBloc>().state;

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.appTitle),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => context.read<AuthBloc>().logout(),
            child: Text(l10n.signOutButton),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: AuthFormLayout(
          child: SaicStaggeredEntrance(
            index: 0,
            child: SaicSurfaceCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: SaicIconBadge(
                      icon: Icons.mark_email_unread_outlined,
                      size: 64,
                      iconSize: 32,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l10n.teacherPendingTitle,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.teacherPendingBody,
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (authState.user?.email != null) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: SaicStatusChip(
                        icon: Icons.alternate_email_rounded,
                        label: authState.user!.email,
                      ),
                    ),
                  ],
                  if (authState.errorMessage != null) ...[
                    const SizedBox(height: 10),
                    SaicInlineFeedback(
                      message: authState.errorMessage!,
                      tone: SaicTone.danger,
                    ),
                  ],
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: authState.isBusy
                        ? null
                        : () => context
                              .read<AuthBloc>()
                              .refreshVerificationStatus(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n.refreshStatusButton),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
