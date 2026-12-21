import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../app/theme/theme_controller.dart';
import '../../../core/config/app_config.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../dashboard/presentation/student_home_screen.dart';
import '../../teacher/presentation/teacher_home_screen.dart';
import 'student_avatar_picker.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.isTeacher});

  final bool isTeacher;

  Future<void> _openEditPhoneDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final ctrl = TextEditingController();
    String? errorText;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(l10n.editPhoneButton),
          content: TextField(
            controller: ctrl,
            enabled: !saving,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: '+88017XXXXXXXX',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(dlgCtx).pop(),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final phone = ctrl.text.trim();
                      if (!RegExp(r'^\+?[0-9]{8,15}$').hasMatch(phone)) {
                        setDlgState(
                          () => errorText =
                              'Enter 8–15 digits with optional leading +',
                        );
                        return;
                      }
                      setDlgState(() {
                        saving = true;
                        errorText = null;
                      });
                      try {
                        await ref
                            .read(academicModulesRepositoryProvider)
                            .updateMyPhone(phone);
                        if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.phoneUpdatedMessage)),
                          );
                        }
                      } catch (err) {
                        setDlgState(() {
                          saving = false;
                          errorText = err.toString();
                        });
                      }
                    },
              child: Text(l10n.editPhoneButton),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _openChangePasswordDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    String? errorText;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(l10n.changePasswordButton),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentCtrl,
                enabled: !saving,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.currentPasswordLabel,
                ),
              ),
              const SizedBox(height: SaicSpacing.xs),
              TextField(
                controller: nextCtrl,
                enabled: !saving,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l10n.newPasswordLabel,
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(dlgCtx).pop(),
              child: Text(l10n.cancelButton),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final curr = currentCtrl.text;
                      final next = nextCtrl.text;
                      if (curr.isEmpty || next.length < 8) {
                        setDlgState(
                          () => errorText =
                              'New password must be at least 8 characters.',
                        );
                        return;
                      }
                      setDlgState(() {
                        saving = true;
                        errorText = null;
                      });
                      try {
                        await ref
                            .read(academicModulesRepositoryProvider)
                            .changeMyPassword(
                              currentPassword: curr,
                              newPassword: next,
                            );
                        if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.passwordChangedMessage),
                            ),
                          );
                        }
                      } catch (err) {
                        setDlgState(() {
                          saving = false;
                          errorText = err.toString();
                        });
                      }
                    },
              child: Text(l10n.changePasswordButton),
            ),
          ],
        ),
      ),
    );
    currentCtrl.dispose();
    nextCtrl.dispose();
  }

  Future<void> _openSetBoardRollDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final ctrl = TextEditingController(
      text: ref.read(authControllerProvider).user?.studentIdNumber ?? '',
    );
    String? errorText;
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Set BTEB Board Roll'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Save your 6–10 digit BTEB Board Roll to automatically load your official results in Results.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'BTEB Board Roll (e.g. 700123)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorText!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final roll = ctrl.text.trim();
                      if (!RegExp(r'^\d{6,10}$').hasMatch(roll)) {
                        setDialogState(
                          () => errorText = 'Enter a 6 to 10 digit Board Roll.',
                        );
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        errorText = null;
                      });
                      try {
                        await ref
                            .read(dioProvider)
                            .patch<Map<String, dynamic>>(
                              '/auth/me/profile',
                              data: {'boardRoll': roll},
                            );
                        await ref
                            .read(authControllerProvider.notifier)
                            .restoreSession();
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } catch (err) {
                        setDialogState(() {
                          saving = false;
                          errorText = err.toString();
                        });
                      }
                    },
              child: const Text('Save Roll'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _confirmLogout(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showSaicConfirmDialog(
      context,
      title: l10n.signOutConfirmTitle,
      message: l10n.signOutConfirmMessage,
      cancelLabel: l10n.cancelButton,
      confirmLabel: l10n.signOutButton,
    );
    if (confirmed) {
      await ref.read(authControllerProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final currentLocale = ref.watch(localeControllerProvider);
    final currentTheme = ref.watch(themeControllerProvider);
    final user = authState.user;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: SaicPortalAppBar(
        title: l10n.profileTabLabel,
        fullName: user?.fullName,
        avatarUrl: user?.avatarUrl,
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(SaicSpacing.md),
            children: [
              // Identity Header
              SaicStaggeredEntrance(
                index: 0,
                child: SaicHeroIdentityCard(
                  greeting: user?.email ?? '',
                  fullName: user?.fullName ?? '',
                  badgeLabel: user?.accountStatus ?? '',
                  verified: user?.isVerified ?? false,
                  avatarUrl: user?.avatarUrl,
                  avatarTooltip: isTeacher ? null : 'Customize profile photo',
                  onAvatarTap: isTeacher
                      ? null
                      : () async {
                          final result = await showStudentAvatarActionSheet(
                            context,
                            ref,
                            hasCustomAvatar:
                                user?.avatarUrl?.trim().isNotEmpty ?? false,
                          );
                          if (!context.mounted || result.message == null) {
                            return;
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(result.message!)),
                          );
                        },
                ),
              ),
              const SizedBox(height: SaicSpacing.lg),

              // Academic / Faculty Profile Info (from verified APIs only; zero College ID URLs)
              SaicSectionHeader(title: l10n.academicDetailsTitle),
              const SizedBox(height: SaicSpacing.xs),
              if (isTeacher)
                ref
                    .watch(teacherAssignmentsProvider)
                    .when(
                      data: (data) => SaicSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _KeyValueRow(
                              label: l10n.designationLabel,
                              value: data.designation,
                            ),
                            const Divider(height: SaicSpacing.md),
                            _KeyValueRow(
                              label: l10n.departmentLabel,
                              value: data.departmentName,
                            ),
                            const Divider(height: SaicSpacing.md),
                            _KeyValueRow(
                              label: l10n.assignedSubjectsCountLabel,
                              value: '${data.assignments.length}',
                            ),
                          ],
                        ),
                      ),
                      loading: () => const SaicLoadingView(),
                      error: (err, _) => SaicErrorState(
                        message: err.toString(),
                        retryLabel: l10n.retryButton,
                        onRetry: () =>
                            ref.invalidate(teacherAssignmentsProvider),
                      ),
                    )
              else ...[
                ref
                    .watch(studentOverviewProvider)
                    .when(
                      data: (overview) => SaicSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _KeyValueRow(
                              label: l10n.studentIdLabel,
                              value:
                                  overview.verifiedStudentIdNumber ??
                                  overview.studentIdNumber,
                            ),
                            const Divider(height: SaicSpacing.md),
                            _KeyValueRow(
                              label: l10n.programLabel,
                              value: overview.programName,
                            ),
                            const Divider(height: SaicSpacing.md),
                            _KeyValueRow(
                              label: l10n.departmentLabel,
                              value: overview.departmentName,
                            ),
                            const Divider(height: SaicSpacing.md),
                            _KeyValueRow(
                              label: l10n.sessionLabel,
                              value: overview.sessionName,
                            ),
                            const Divider(height: SaicSpacing.md),
                            _KeyValueRow(
                              label: l10n.termLabel,
                              value: overview.termName,
                            ),
                            const Divider(height: SaicSpacing.md),
                            _KeyValueRow(
                              label: l10n.batchLabel,
                              value:
                                  '${overview.batchName} (${overview.sectionName})',
                            ),
                          ],
                        ),
                      ),
                      loading: () => const SaicLoadingView(),
                      error: (err, _) => SaicErrorState(
                        message: err.toString(),
                        retryLabel: l10n.retryButton,
                        onRetry: () => ref.invalidate(studentOverviewProvider),
                      ),
                    ),
                const SizedBox(height: SaicSpacing.xs),
                Text(
                  l10n.privacyIdNotice,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: SaicSpacing.lg),

              // Account Settings: Language & Theme
              SaicSectionHeader(title: l10n.accountSettingsTitle),
              const SizedBox(height: SaicSpacing.xs),
              SaicSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.languagePreferenceLabel,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: SaicSpacing.xs),
                    Wrap(
                      spacing: SaicSpacing.xs,
                      children: [
                        ChoiceChip(
                          label: Text(l10n.languageEnglish),
                          selected: currentLocale.languageCode == 'en',
                          onSelected: (_) => ref
                              .read(localeControllerProvider.notifier)
                              .setLocale(const Locale('en')),
                        ),
                        ChoiceChip(
                          label: Text(l10n.languageBangla),
                          selected: currentLocale.languageCode == 'bn',
                          onSelected: (_) => ref
                              .read(localeControllerProvider.notifier)
                              .setLocale(const Locale('bn')),
                        ),
                      ],
                    ),
                    const Divider(height: SaicSpacing.lg),
                    Text(
                      l10n.themePreferenceLabel,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: SaicSpacing.xs),
                    Wrap(
                      spacing: SaicSpacing.xs,
                      runSpacing: SaicSpacing.xxs,
                      children: [
                        for (final option in [
                          (ThemeMode.system, l10n.themeSystemLabel),
                          (ThemeMode.light, l10n.themeLightLabel),
                          (ThemeMode.dark, l10n.themeDarkLabel),
                        ])
                          ChoiceChip(
                            label: Text(option.$2),
                            selected: currentTheme == option.$1,
                            onSelected: (_) => ref
                                .read(themeControllerProvider.notifier)
                                .setThemeMode(option.$1),
                          ),
                      ],
                    ),
                    const Divider(height: SaicSpacing.lg),
                    _KeyValueRow(
                      label: l10n.defaultTimezoneLabel,
                      value: AppConfig.defaultTimezone,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: SaicSpacing.md),

              Wrap(
                spacing: SaicSpacing.xs,
                runSpacing: SaicSpacing.xs,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => context.push(
                      isTeacher ? '/teacher/id-card' : '/student/id-card',
                    ),
                    icon: const Icon(Icons.credit_card_outlined, size: 18),
                    label: const Text('Digital ID Card & Edit Info'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openEditPhoneDialog(context, ref, l10n),
                    icon: const Icon(Icons.phone_outlined, size: 18),
                    label: Text(l10n.editPhoneButton),
                  ),
                  if (!isTeacher)
                    OutlinedButton.icon(
                      onPressed: () => _openSetBoardRollDialog(context, ref),
                      icon: const Icon(Icons.badge_outlined, size: 18),
                      label: const Text('Set Board Roll'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _openChangePasswordDialog(context, ref, l10n),
                    icon: const Icon(Icons.lock_outline, size: 18),
                    label: Text(l10n.changePasswordButton),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push(
                      isTeacher ? '/teacher/security' : '/student/security',
                    ),
                    icon: const Icon(Icons.shield_outlined, size: 18),
                    label: const Text('Security & Verify Email'),
                  ),
                ],
              ),
              const SizedBox(height: SaicSpacing.md),

              OutlinedButton.icon(
                onPressed: () => _confirmLogout(context, ref, l10n),
                icon: const Icon(Icons.logout),
                label: Text(l10n.signOutButton),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labelText = Text(
      label,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: scheme.onSurfaceVariant),
    );
    final valueText = Text(
      value,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(fontWeight: FontWeight.w600),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 300 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              labelText,
              const SizedBox(height: SaicSpacing.xxs),
              valueText,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: labelText),
            const SizedBox(width: SaicSpacing.xs),
            Expanded(
              flex: 3,
              child: Align(alignment: Alignment.topRight, child: valueText),
            ),
          ],
        );
      },
    );
  }
}
