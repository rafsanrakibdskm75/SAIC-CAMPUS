import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../app/theme/theme_cubit.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/config/app_config.dart';
import '../../../core/demo/saic_demo_session.dart';
import '../../../core/localization/locale_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_glass_widgets.dart';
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
  Map<String, dynamic>? _pendingProfileRequest;
  Map<String, dynamic>? _latestProfileRequest;
  bool _cancellingRequest = false;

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
    _loadProfileRequestStatus();
  }

  Future<void> _loadProfileRequestStatus() async {
    if (SaicDemoSession.isActive) return;
    try {
      final dio = context.read<Dio>();
      final res = await dio.get<Map<String, dynamic>>(
        '/auth/me/profile-update-request',
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (!mounted) return;
      setState(() {
        _pendingProfileRequest =
            data?['pendingRequest'] as Map<String, dynamic>?;
        _latestProfileRequest =
            data?['latestRequest'] as Map<String, dynamic>?;
      });
    } catch (_) {
      // Non-critical status banner; fail silently if offline.
    }
  }

  Future<void> _refreshAll() async {
    context.read<AuthBloc>().add(const AuthRestoreRequested());
    await Future.wait([
      _loadProfileRequestStatus(),
      if (widget.isTeacher)
        _teacherAssignmentsCubit?.load() ?? Future<void>.value()
      else
        _studentOverviewCubit?.load() ?? Future<void>.value(),
    ]);
  }

  Future<void> _openEditFullProfile() async {
    final route = widget.isTeacher
        ? '/teacher/edit-profile'
        : '/student/edit-profile';
    final updated = await context.push<bool>(route);
    if (updated == true && mounted) {
      await _refreshAll();
    }
  }

  Future<void> _cancelPendingRequest() async {
    final id = _pendingProfileRequest?['id']?.toString();
    if (id == null || id.isEmpty || _cancellingRequest) return;
    setState(() => _cancellingRequest = true);
    try {
      await context.read<Dio>().delete<Map<String, dynamic>>(
        '/auth/me/profile-update-request/$id',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pending profile request cancelled.')),
      );
      await _loadProfileRequestStatus();
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            SaicApiError.message(
              err,
              fallback: 'Unable to cancel pending request.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _cancellingRequest = false);
    }
  }

  @override
  void dispose() {
    _studentOverviewCubit?.close();
    _teacherAssignmentsCubit?.close();
    super.dispose();
  }

  String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'SC';
    if (words.length == 1) return words.first[0].toUpperCase();
    return '${words.first[0]}${words.last[0]}'.toUpperCase();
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

  void _openAcademicInfoSheet(BuildContext context, AppLocalizations l10n) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: isDark
          ? SaicSurfaceColors.darkContent
          : SaicSurfaceColors.lightContent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            SaicSpacing.md,
            0,
            SaicSpacing.md,
            SaicSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.academicDetailsTitle,
                style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: SaicSpacing.md),
              if (widget.isTeacher)
                BlocBuilder<
                  AsyncDataCubit<TeacherAssignmentsResponseDto>,
                  AsyncDataState<TeacherAssignmentsResponseDto>
                >(
                  bloc: _teacherAssignmentsCubit,
                  builder: (_, state) => switch (state) {
                    AsyncSuccess<TeacherAssignmentsResponseDto>(:final data) =>
                      Column(
                        mainAxisSize: MainAxisSize.min,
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
              else
                BlocBuilder<
                  AsyncDataCubit<StudentAcademicOverviewDto>,
                  AsyncDataState<StudentAcademicOverviewDto>
                >(
                  bloc: _studentOverviewCubit,
                  builder: (_, state) => switch (state) {
                    AsyncSuccess<StudentAcademicOverviewDto>(
                      data: final overview,
                    ) =>
                      Column(
                        mainAxisSize: MainAxisSize.min,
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
                    AsyncFailure<StudentAcademicOverviewDto>(:final message) =>
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: () => _studentOverviewCubit?.load(),
                      ),
                    _ => const SaicLoadingView(),
                  },
                ),
              const SizedBox(height: SaicSpacing.md),
              Wrap(
                spacing: SaicSpacing.xs,
                runSpacing: SaicSpacing.xs,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _openEditPhoneDialog(context, l10n);
                    },
                    icon: const Icon(Icons.phone_outlined, size: 18),
                    label: Text(l10n.editPhoneButton),
                  ),
                  if (!widget.isTeacher)
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _openSetBoardRollDialog(context);
                      },
                      icon: const Icon(Icons.badge_outlined, size: 18),
                      label: const Text('Set Board Roll'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAppSettingsSheet(BuildContext context, AppLocalizations l10n) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: isDark
          ? SaicSurfaceColors.darkContent
          : SaicSurfaceColors.lightContent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            SaicSpacing.md,
            0,
            SaicSpacing.md,
            SaicSpacing.lg,
          ),
          child: Builder(
            builder: (innerCtx) {
              final currentLocale = innerCtx.watch<LocaleCubit>().state;
              final currentTheme = innerCtx.watch<ThemeCubit>().state;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'App Settings',
                    style: Theme.of(innerCtx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: SaicSpacing.md),
                  Text(
                    l10n.languagePreferenceLabel,
                    style: Theme.of(innerCtx).textTheme.labelLarge?.copyWith(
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
                        onSelected: (_) => innerCtx
                            .read<LocaleCubit>()
                            .setLocale(const Locale('en')),
                      ),
                      ChoiceChip(
                        label: Text(l10n.languageBangla),
                        selected: currentLocale.languageCode == 'bn',
                        onSelected: (_) => innerCtx
                            .read<LocaleCubit>()
                            .setLocale(const Locale('bn')),
                      ),
                    ],
                  ),
                  const Divider(height: SaicSpacing.lg),
                  Text(
                    l10n.themePreferenceLabel,
                    style: Theme.of(innerCtx).textTheme.labelLarge?.copyWith(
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
                          onSelected: (_) => innerCtx
                              .read<ThemeCubit>()
                              .setThemeMode(option.$1),
                        ),
                    ],
                  ),
                  const Divider(height: SaicSpacing.lg),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SaicPastelIconTile.blue(
                      icon: Icons.notifications_active_outlined,
                      size: 40,
                      iconSize: 20,
                    ),
                    title: const Text('Notification Preferences'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      context.push(
                        widget.isTeacher
                            ? '/teacher/notifications/preferences'
                            : '/student/notifications/preferences',
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _openHelpSupportSheet(BuildContext context, AppLocalizations l10n) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: isDark
          ? SaicSurfaceColors.darkContent
          : SaicSurfaceColors.lightContent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            SaicSpacing.md,
            0,
            SaicSpacing.md,
            SaicSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Help & Support',
                style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: SaicSpacing.sm),
              Text(
                'SAIC Institute of Management & Technology',
                style: Theme.of(sheetCtx).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: SaicSpacing.xs),
              Text(
                l10n.privacyIdNotice,
                style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Divider(height: SaicSpacing.lg),
              _KeyValueRow(
                label: l10n.defaultTimezoneLabel,
                value: AppConfig.defaultTimezone,
              ),
            ],
          ),
        ),
      ),
    );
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
    final user = authState.user;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final pageBg = isDark
        ? SaicSurfaceColors.darkPage
        : SaicSurfaceColors.lightPage;
    final dockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;

    final fullName = user?.fullName ?? '';
    final studentId = user?.uniqueId ?? user?.studentIdNumber;
    final isVerified = user?.isVerified ?? false;
    final hasAvatar = user?.avatarUrl?.trim().isNotEmpty ?? false;

    final menuItems = <({
      IconData icon,
      String title,
      VoidCallback onTap,
    })>[
      (
        icon: Icons.person_outline_rounded,
        title: 'Personal Information',
        onTap: _openEditFullProfile,
      ),
      (
        icon: Icons.school_outlined,
        title: 'Academic Info',
        onTap: () => _openAcademicInfoSheet(context, l10n),
      ),
      if (!widget.isTeacher)
        (
          icon: Icons.account_balance_wallet_outlined,
          title: 'Payment History',
          onTap: () => context.push('/student/fees'),
        ),
      (
        icon: Icons.badge_outlined,
        title: 'Digital ID Card',
        onTap: () => context.push(
          widget.isTeacher ? '/teacher/id-card' : '/student/id-card',
        ),
      ),
      (
        icon: Icons.lock_outline_rounded,
        title: 'Change Password',
        onTap: () => context.push(
          widget.isTeacher ? '/teacher/security' : '/student/security',
        ),
      ),
      (
        icon: Icons.tune_rounded,
        title: 'App Settings',
        onTap: () => _openAppSettingsSheet(context, l10n),
      ),
      (
        icon: Icons.help_outline_rounded,
        title: 'Help & Support',
        onTap: () => _openHelpSupportSheet(context, l10n),
      ),
    ];

    return Scaffold(
      backgroundColor: pageBg,
      appBar: SaicPageAppBar(
        title: Text(l10n.profileTabLabel),
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            SaicSpacing.md,
            SaicSpacing.md,
            SaicSpacing.md,
            SaicSpacing.lg + dockClearance,
          ),
          children: [
            // Centered Avatar + Name + ID + Verified Pill
            SaicStaggeredEntrance(
              index: 0,
              child: Column(
                children: [
                  GestureDetector(
                    onTap: widget.isTeacher
                        ? null
                        : () async {
                            final result = await showStudentAvatarActionSheet(
                              context,
                              hasCustomAvatar: hasAvatar,
                            );
                            if (!context.mounted || result.message == null) {
                              return;
                            }
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(result.message!)),
                            );
                          },
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: SaicPalette.skySoft,
                            border: Border.all(
                              color: isDark
                                  ? SaicSurfaceColors.darkContent
                                  : Colors.white,
                              width: 3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: SaicPalette.skyPrimary.withValues(
                                  alpha: 0.14,
                                ),
                                blurRadius: 18,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: hasAvatar
                              ? ClipOval(
                                  child: Image.network(
                                    user!.avatarUrl!.trim(),
                                    width: 96,
                                    height: 96,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Center(
                                      child: Text(
                                        _initials(fullName),
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: SaicPalette.skyPrimary,
                                            ),
                                      ),
                                    ),
                                  ),
                                )
                              : Center(
                                  child: Text(
                                    _initials(fullName),
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          color: SaicPalette.skyPrimary,
                                        ),
                                  ),
                                ),
                        ),
                        if (!widget.isTeacher)
                          Positioned(
                            right: -2,
                            bottom: 2,
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: SaicPalette.skyPrimary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: pageBg,
                                  width: 2.5,
                                ),
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: SaicSpacing.sm),
                  Text(
                    fullName.isNotEmpty ? fullName : 'User',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (widget.isTeacher)
                    BlocBuilder<
                      AsyncDataCubit<TeacherAssignmentsResponseDto>,
                      AsyncDataState<TeacherAssignmentsResponseDto>
                    >(
                      bloc: _teacherAssignmentsCubit,
                      builder: (_, state) {
                        final subtitle = switch (state) {
                          AsyncSuccess<TeacherAssignmentsResponseDto>(
                            :final data,
                          ) =>
                            data.designation,
                          _ => user?.email ?? '',
                        };
                        return Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        );
                      },
                    )
                  else if (studentId != null && studentId.isNotEmpty)
                    Text(
                      '${l10n.studentIdLabel}: $studentId',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  const SizedBox(height: SaicSpacing.xs),
                  if (isVerified)
                    SaicStatusChip(
                      label: l10n.verifiedBadge,
                      tone: SaicTone.success,
                      icon: Icons.check_circle_rounded,
                    )
                  else if ((user?.accountStatus ?? '').isNotEmpty)
                    SaicStatusChip(
                      label: user!.accountStatus,
                      tone: SaicTone.info,
                    ),
                ],
              ),
            ),
            const SizedBox(height: SaicSpacing.lg),

            // Pending / Declined Profile Update Request Banner
            if (_pendingProfileRequest != null) ...[
              SaicSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.hourglass_top_rounded,
                          size: 18,
                          color: scheme.tertiary,
                        ),
                        const SizedBox(width: SaicSpacing.xs),
                        Expanded(
                          child: Text(
                            'Profile Update Pending Admin Approval',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: SaicSpacing.xxs),
                    Text(
                      '${((_pendingProfileRequest!['diff'] as List?) ?? const []).length} field(s) submitted for review. Your profile will update automatically once approved.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: SaicSpacing.xs),
                    Wrap(
                      spacing: SaicSpacing.xs,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _openEditFullProfile,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('View / Edit Request'),
                        ),
                        TextButton(
                          onPressed: _cancellingRequest
                              ? null
                              : _cancelPendingRequest,
                          child: Text(
                            _cancellingRequest
                                ? 'Cancelling...'
                                : 'Cancel Request',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: SaicSpacing.md),
            ] else if (_latestProfileRequest?['status'] == 'REJECTED') ...[
              SaicSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Last Profile Update Request Declined',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: scheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if ((_latestProfileRequest?['reviewNotes'] ?? '')
                        .toString()
                        .isNotEmpty) ...[
                      const SizedBox(height: SaicSpacing.xxs),
                      Text(
                        'Admin note: ${_latestProfileRequest!['reviewNotes']}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: SaicSpacing.md),
            ],

            // Grouped White Rounded Menu Card
            SaicStaggeredEntrance(
              index: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? SaicSurfaceColors.darkContent : Colors.white,
                  borderRadius: BorderRadius.circular(SaicRadius.xl),
                  border: Border.all(
                    color: isDark
                        ? scheme.outlineVariant
                        : SaicPalette.iceBorder,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.24)
                          : SaicPalette.skyPrimary.withValues(alpha: 0.06),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Material(
                  color: Colors.transparent,
                  child: Column(
                    children: [
                      for (var i = 0; i < menuItems.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 68,
                            color: isDark
                                ? scheme.outlineVariant
                                : SaicPalette.iceBorder,
                          ),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: SaicSpacing.md,
                            vertical: 4,
                          ),
                          leading: SaicPastelIconTile.blue(
                            icon: menuItems[i].icon,
                            size: 40,
                            iconSize: 20,
                          ),
                          title: Text(
                            menuItems[i].title,
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                          onTap: menuItems[i].onTap,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: SaicSpacing.lg),

            // Sign Out Button
            SaicStaggeredEntrance(
              index: 2,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(
                    color: scheme.error.withValues(alpha: 0.35),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(SaicRadius.lg),
                  ),
                ),
                onPressed: () => _confirmLogout(context, l10n),
                icon: const Icon(Icons.logout_rounded),
                label: Text(
                  l10n.signOutButton,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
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
      textAlign: TextAlign.right,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w700,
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
