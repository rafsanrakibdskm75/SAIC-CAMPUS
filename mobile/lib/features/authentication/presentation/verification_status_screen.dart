import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/auth_controller.dart';
import 'college_id_picker.dart';
import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';

class VerificationStatusScreen extends ConsumerStatefulWidget {
  const VerificationStatusScreen({super.key});

  @override
  ConsumerState<VerificationStatusScreen> createState() =>
      _VerificationStatusScreenState();
}

class _VerificationStatusScreenState
    extends ConsumerState<VerificationStatusScreen> {
  final _studentIdController = TextEditingController();
  PickedCollegeIdFile? _replacementFile;
  String? _pickerError;

  @override
  void dispose() {
    _studentIdController.dispose();
    super.dispose();
  }

  Future<void> _pickReplacement() async {
    try {
      final picked = await ref.read(collegeIdPickerProvider)();
      if (!mounted) return;
      if (picked != null) {
        setState(() {
          _replacementFile = picked;
          _pickerError = null;
        });
      }
    } on CollegeIdPickerException catch (error) {
      if (!mounted) return;
      setState(() => _pickerError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _pickerError =
            'Unable to attach College ID image. Please try again.',
      );
    }
  }

  Future<void> _resubmit() async {
    await ref
        .read(authControllerProvider.notifier)
        .resubmitVerification(
          studentIdNumber: _studentIdController.text.trim().isEmpty
              ? null
              : _studentIdController.text.trim(),
          collegeIdBytes: _replacementFile?.bytes,
          filename: _replacementFile?.filename,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final accountStatus =
        authState.verificationStatus?.accountStatus ??
        authState.user?.accountStatus ??
        'PENDING_VERIFICATION';
    final rejectionReason = authState.verificationStatus?.rejectionReason;

    final String title;
    final String body;
    switch (accountStatus) {
      case 'UNDER_REVIEW':
        title = l10n.verificationUnderReviewTitle;
        body = l10n.verificationUnderReviewBody;
      case 'REJECTED':
        title = l10n.verificationRejectedTitle;
        body = rejectionReason != null && rejectionReason.isNotEmpty
            ? '${l10n.rejectionReasonLabel} $rejectionReason'
            : l10n.verificationPendingBody;
      case 'SUSPENDED':
      case 'DEACTIVATED':
        title = l10n.verificationSuspendedTitle;
        body = 'Status: $accountStatus';
      default:
        title = l10n.verificationPendingTitle;
        body = l10n.verificationPendingBody;
    }

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.appTitle),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            child: Text(l10n.signOutButton),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SaicStaggeredEntrance(
                index: 0,
                child: SaicSurfaceCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SaicIconBadge(
                            icon: accountStatus == 'REJECTED'
                                ? Icons.error_outline_rounded
                                : Icons.verified_user_outlined,
                            tone: accountStatus == 'REJECTED'
                                ? SaicTone.danger
                                : SaicTone.warning,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(body, style: Theme.of(context).textTheme.bodyMedium),
                      if (authState.verificationStatus?.studentIdNumber !=
                          null) ...[
                        const SizedBox(height: 12),
                        SaicStatusChip(
                          icon: Icons.badge_outlined,
                          tone: SaicTone.info,
                          label:
                              '${l10n.studentIdLabel}: ${authState.verificationStatus!.studentIdNumber}',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (accountStatus == 'REJECTED') ...[
                TextField(
                  controller: _studentIdController,
                  decoration: InputDecoration(
                    labelText: l10n.studentIdLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _pickReplacement,
                  icon: const Icon(Icons.upload_file),
                  label: Text(l10n.attachCollegeIdButton),
                ),
                if (_replacementFile != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${l10n.collegeIdAttachedLabel}: ${_replacementFile!.filename}',
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: authState.isBusy ? null : _resubmit,
                  child: Text(l10n.resubmitButton),
                ),
              ],
              if (_pickerError != null || authState.errorMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _pickerError ?? authState.errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: authState.isBusy
                    ? null
                    : () => ref
                          .read(authControllerProvider.notifier)
                          .refreshVerificationStatus(),
                child: Text(l10n.refreshStatusButton),
              ),
            ],
          ),
        ),
      )
      ),
    );
  }
}
