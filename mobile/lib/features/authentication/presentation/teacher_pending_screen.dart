import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../authentication/application/auth_controller.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/saic_app_bar.dart';

/// Shown to a teacher whose account is not yet VERIFIED — for example, a
/// teacher whose invitation link has not been accepted yet (INCOMPLETE status).
///
/// This screen does NOT call GET /verification/status, which is a student-only
/// endpoint that returns 404 for accounts without a student profile.
class TeacherPendingScreen extends ConsumerWidget {
  const TeacherPendingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.appTitle),
        actions: [
          TextButton(
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            child: Text(l10n.signOutButton),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.email_outlined, size: 56),
              const SizedBox(height: 20),
              Text(
                l10n.teacherPendingTitle,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.teacherPendingBody,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              if (authState.user?.email != null) ...[
                const SizedBox(height: 8),
                Text(
                  authState.user!.email,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
              if (authState.errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  authState.errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      )
      ),
    );
  }
}
