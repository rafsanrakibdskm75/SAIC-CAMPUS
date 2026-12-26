import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../app/theme/theme_cubit.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/config/app_config.dart';
import '../../../core/localization/locale_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/data/auth_repository.dart';
import 'student_avatar_picker.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.isTeacher});

  final bool isTeacher;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  AsyncDataCubit<StudentAcademicOverviewDto>? _studentOverviewCubit;
  AsyncDataCubit<TeacherAssignmentsResponseDto>? _teacherAssignmentsCubit;

  @override
  void initState() {
    super.initState();
    final authRepo = context.read<AuthRepository>();
    if (widget.isTeacher) {
      _teacherAssignmentsCubit = AsyncDataCubit(
        authRepo.fetchTeacherAssignments,
        fallbackErrorMessage: 'Unable to load faculty details.',
      );
    } else {
      _studentOverviewCubit = AsyncDataCubit(
        authRepo.fetchStudentAcademicOverview,
        fallbackErrorMessage: 'Unable to load academic details.',
      );
    }
  }

  @override
  void dispose() {
    _studentOverviewCubit?.close();
    _teacherAssignmentsCubit?.close();
    super.dispose();
  }

  Future<void> _openEditPhoneDialog(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final repo = context.read<AcademicModulesRepository>();
    final ctrl = TextEditingController();
    String? errorText;
    var saving = false;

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
                        await repo.updateMyPhone(phone);
                        if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.phoneUpdatedMessage)),
                          );
                        }
                      } catch (err) {
                        if (!ctx.mounted) return;
                        setDlgState(() {
                          saving = false;
                          errorText = SaicApiError.message(
                            err,
                            fallback: 'Unable to update phone number.',
                          );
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
    AppLocalizations l10n,
  ) async {
    final repo = context.read<AcademicModulesRepository>();
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    String? errorText;
    var saving = false;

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
                        await repo.changeMyPassword(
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
                        if (!ctx.mounted) return;
                        setDlgState(() {
                          saving = false;
                          errorText = SaicApiError.message(
                            err,
                            fallback: 'Unable to change password.',
                          );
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

  Future<void> _openSetBoardRollDialog(BuildContext context) async {
    final dio = context.read<Dio>();
    final authBloc = context.read<AuthBloc>();
    final ctrl = TextEditingController(
      text: authBloc.state.user?.studentIdNumber ?? '',
    );
    String? errorText;
    var saving = false;
    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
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
              onPressed: saving ? null : () => Navigator.of(dlgCtx).pop(),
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
                        await dio.patch<Map<String, dynamic>>(
                          '/auth/me/profile',
                          data: {'boardRoll': roll},
                        );
                        authBloc.add(const AuthRestoreRequested());
                        if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                      } catch (err) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          errorText = SaicApiError.message(
                            err,
                            fallback: 'Unable to save Board Roll.',
                          );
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
    AppLocalizations l10n,
  ) async {
    final confirmed = await showSaicConfirmDialog(
      context,
      title: l10n.signOutConfirmTitle,
      message: l10n.signOutConfirmMessage,
      cancelLabel: l10n.cancelButton,
      confirmLabel: l10n.signOutButton,
    );
    if (confirmed && context.mounted) {
      await context.read<AuthBloc>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = context.watch<AuthBloc>().state;
    final currentLocale = context.watch<LocaleCubit>().state;
    final currentTheme = context.watch<ThemeCubit>().state;
    final user = authState.user;
    final scheme = Theme.of(context).colorScheme;
    final dockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;

    return Scaffold(
      appBar: widget.isTeacher
          ? SaicPortalAppBar(
              title: l10n.profileTabLabel,
              fullName: user?.fullName,
              avatarUrl: user?.avatarUrl,
            )
          : SaicPageAppBar(title: Text(l10n.profileTabLabel)),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              SaicSpacing.md,
              SaicSpacing.md,
              SaicSpacing.md,
              SaicSpacing.lg + dockClearance,
            ),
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
                  avatarTooltip: widget.isTeacher
                      ? null
                      : 'Customize profile photo',
                  onAvatarTap: widget.isTeacher
                      ? null
                      : () async {
                          final result = await showStudentAvatarActionSheet(
                            context,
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

              SaicSectionHeader(title: l10n.academicDetailsTitle),
              const SizedBox(height: SaicSpacing.xs),
              if (widget.isTeacher)
                BlocBuilder<
                  AsyncDataCubit<TeacherAssignmentsResponseDto>,
                  AsyncDataState<TeacherAssignmentsResponseDto>
                >(
                  bloc: _teacherAssignmentsCubit,
                  builder: (context, state) => switch (state) {
                    AsyncSuccess<TeacherAssignmentsResponseDto>(:final data) =>
                      SaicSurfaceCard(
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
                    AsyncFailure<TeacherAssignmentsResponseDto>(
                      :final message,
                    ) =>
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: () => _teacherAssignmentsCubit?.load(),
                      ),
                    _ => const SaicLoadingView(),
                  },
                )
              else ...[
                BlocBuilder<
                  AsyncDataCubit<StudentAcademicOverviewDto>,
                  AsyncDataState<StudentAcademicOverviewDto>
                >(
                  bloc: _studentOverviewCubit,
                  builder: (context, state) => switch (state) {
                    AsyncSuccess<StudentAcademicOverviewDto>(
                      data: final overview,
                    ) =>
                      SaicSurfaceCard(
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
                    AsyncFailure<StudentAcademicOverviewDto>(:final message) =>
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: () => _studentOverviewCubit?.load(),
                      ),
                    _ => const SaicLoadingView(),
                  },
                ),
                const SizedBox(height: SaicSpacing.xs),
                Text(
                  l10n.privacyIdNotice,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: SaicSpacing.lg),

              SaicSectionHeader(title: l10n.accountSettingsTitle),
              const SizedBox(height: SaicSpacing.xs),
              SaicSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.languagePreferenceLabel,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: SaicSpacing.xs),
                    Wrap(
                      spacing: SaicSpacing.xs,
                      children: [
                        ChoiceChip(
                          label: Text(l10n.languageEnglish),
                          selected: currentLocale.languageCode == 'en',
                          onSelected: (_) => context
                              .read<LocaleCubit>()
                              .setLocale(const Locale('en')),
                        ),
                        ChoiceChip(
                          label: Text(l10n.languageBangla),
                          selected: currentLocale.languageCode == 'bn',
                          onSelected: (_) => context
                              .read<LocaleCubit>()
                              .setLocale(const Locale('bn')),
                        ),
                      ],
                    ),
                    const Divider(height: SaicSpacing.lg),
                    Text(
                      l10n.themePreferenceLabel,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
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
                            onSelected: (_) => context
                                .read<ThemeCubit>()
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
                      widget.isTeacher ? '/teacher/id-card' : '/student/id-card',
                    ),
                    icon: const Icon(Icons.credit_card_outlined, size: 18),
                    label: const Text('Digital ID Card & Edit Info'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openEditPhoneDialog(context, l10n),
                    icon: const Icon(Icons.phone_outlined, size: 18),
                    label: Text(l10n.editPhoneButton),
                  ),
                  if (!widget.isTeacher)
                    OutlinedButton.icon(
                      onPressed: () => _openSetBoardRollDialog(context),
                      icon: const Icon(Icons.badge_outlined, size: 18),
                      label: const Text('Set Board Roll'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _openChangePasswordDialog(context, l10n),
                    icon: const Icon(Icons.lock_outline, size: 18),
                    label: Text(l10n.changePasswordButton),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push(
                      widget.isTeacher ? '/teacher/security' : '/student/security',
                    ),
                    icon: const Icon(Icons.shield_outlined, size: 18),
                    label: const Text('Security & Verify Email'),
                  ),
                ],
              ),
              const SizedBox(height: SaicSpacing.md),

              OutlinedButton.icon(
                onPressed: () => _confirmLogout(context, l10n),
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
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    );
    final valueText = Text(
      value,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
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
