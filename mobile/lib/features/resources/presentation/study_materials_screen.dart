import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/download_launcher.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../authentication/data/auth_repository.dart';
import '../../notifications/application/notifications_bloc.dart';

class StudyMaterialsScreen extends StatefulWidget {
  const StudyMaterialsScreen({super.key});

  @override
  State<StudyMaterialsScreen> createState() => _StudyMaterialsScreenState();
}

class _StudyMaterialsScreenState extends State<StudyMaterialsScreen> {
  late final AsyncDataCubit<StudentAcademicOverviewDto> _overviewCubit;
  late final AsyncDataCubit<List<StudyMaterialDto>> _materialsCubit;
  String? _selectedOfferingId;
  String? _statusMessage;
  bool _statusError = false;
  final Set<String> _downloading = {};

  @override
  void initState() {
    super.initState();
    final authRepo = context.read<AuthRepository>();
    final modulesRepo = context.read<AcademicModulesRepository>();
    _overviewCubit = AsyncDataCubit(
      authRepo.fetchStudentAcademicOverview,
      fallbackErrorMessage: 'Unable to load academic overview.',
    );
    _materialsCubit = AsyncDataCubit(
      modulesRepo.fetchStudentMaterials,
      fallbackErrorMessage: 'Unable to load study materials.',
    );
  }

  @override
  void dispose() {
    _overviewCubit.close();
    _materialsCubit.close();
    super.dispose();
  }

  Future<void> _requestDownload(StudyMaterialDto item) async {
    if (_downloading.contains(item.id)) return;
    final repo = context.read<AcademicModulesRepository>();
    final launcher = context.read<DownloadLauncher>();
    setState(() {
      _downloading.add(item.id);
      _statusMessage = null;
    });
    try {
      final result = await repo.fetchMaterialDownload(item.id);
      final url = (result['downloadUrl'] as String?) ?? '';
      await launcher.launchDownload(url);
      if (!mounted) return;
      final filename = (result['filename'] as String?) ?? item.originalFilename;
      setState(() {
        _statusMessage = filename;
        _statusError = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _statusMessage = SaicApiError.message(
          err,
          fallback: 'Unable to open study material.',
        );
        _statusError = true;
      });
    } finally {
      if (mounted) setState(() => _downloading.remove(item.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.select((AuthBloc bloc) => bloc.state.user);
    final unreadCount = context.select(
      (NotificationsBloc bloc) => bloc.state.unreadCount,
    );
    final bottomDockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;
    final listPadding = EdgeInsets.fromLTRB(
      SaicSpacing.md,
      SaicSpacing.md,
      SaicSpacing.md,
      SaicSpacing.md + bottomDockClearance,
    );

    return Scaffold(
      appBar: SaicPortalAppBar(
        title: l10n.studyMaterialsTitle,
        fullName: user?.fullName,
        avatarUrl: user?.avatarUrl,
        unreadNotificationsCount: unreadCount,
        onNotificationsPressed: () => context.push('/student/notifications'),
        onProfilePressed: () =>
            RoleShellScope.maybeOf(context)?.openProfileDrawer?.call(),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () => Future.wait([
              _overviewCubit.refresh(),
              _materialsCubit.refresh(),
            ]),
            child: BlocBuilder<
              AsyncDataCubit<StudentAcademicOverviewDto>,
              AsyncDataState<StudentAcademicOverviewDto>
            >(
              bloc: _overviewCubit,
              builder: (context, overviewState) => switch (overviewState) {
                AsyncSuccess<StudentAcademicOverviewDto>(
                  data: final overview,
                ) => () {
                final offerings = overview.subjectOfferings;
                final activeSelection =
                    offerings.any((o) => o.id == _selectedOfferingId)
                    ? _selectedOfferingId
                    : null;

                final headerWidgets = <Widget>[
                  if (_statusMessage != null) ...[
                    SaicInlineFeedback(
                      message: _statusMessage!,
                      tone: _statusError ? SaicTone.danger : SaicTone.info,
                    ),
                    const SizedBox(height: SaicSpacing.sm),
                  ],
                  if (offerings.isNotEmpty) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text(l10n.allSubjectsFilter),
                            selected: activeSelection == null,
                            onSelected: (_) =>
                                setState(() => _selectedOfferingId = null),
                          ),
                          ...offerings.map(
                            (o) => Padding(
                              padding: const EdgeInsets.only(
                                left: SaicSpacing.xs,
                              ),
                              child: ChoiceChip(
                                label: Text(o.subjectCode),
                                selected: activeSelection == o.id,
                                onSelected: (_) =>
                                    setState(() => _selectedOfferingId = o.id),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SaicSpacing.md),
                  ],
                ];

                return BlocBuilder<
                  AsyncDataCubit<List<StudyMaterialDto>>,
                  AsyncDataState<List<StudyMaterialDto>>
                >(
                  bloc: _materialsCubit,
                  builder: (context, matState) => switch (matState) {
                    AsyncSuccess<List<StudyMaterialDto>>(
                      data: final materials,
                    ) => () {
                    final filtered = activeSelection == null
                        ? materials
                        : materials
                              .where(
                                (m) => m.subjectOfferingId == activeSelection,
                              )
                              .toList();

                    return SaicLazyListView<StudyMaterialDto>(
                      items: filtered,
                      padding: listPadding,
                      itemSpacing: SaicSpacing.xs,
                      headerWidgets: headerWidgets,
                      emptyWidget: Column(
                        children: [
                          SaicEmptyState(
                            icon: Icons.folder_open_outlined,
                            title: l10n.materialsEmptyTitle,
                            description: l10n.materialsEmptyBody,
                          ),
                          if (offerings.isNotEmpty) ...[
                            const SizedBox(height: SaicSpacing.lg),
                            SaicSectionHeader(
                              title: l10n.enrolledSubjectsTitle,
                            ),
                            const SizedBox(height: SaicSpacing.xs),
                            ...offerings
                                .where(
                                  (o) =>
                                      activeSelection == null ||
                                      o.id == activeSelection,
                                )
                                .map(
                                  (o) => Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: SaicSpacing.xs,
                                    ),
                                    child: SaicSurfaceCard(
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.picture_as_pdf_outlined,
                                          ),
                                          const SizedBox(width: SaicSpacing.sm),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${o.subjectCode} — ${o.subjectName}',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                                Text(
                                                  l10n.materialsEmptyTitle,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                          ],
                        ],
                      ),
                      itemBuilder: (context, mat, index) {
                        return SaicStaggeredEntrance(
                          index: index,
                          child: SaicSurfaceCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SaicDetailHeading(
                                  icon: Icons.description_outlined,
                                  title: mat.title,
                                  subtitle: mat.description,
                                  trailing: SaicStatusChip(
                                    label: mat.subjectCode,
                                    tone: SaicTone.info,
                                  ),
                                ),
                                const SizedBox(height: SaicSpacing.xs),
                                Text(
                                  '${mat.originalFilename} • ${(mat.sizeBytes / 1024).ceil()} KB',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: OutlinedButton.icon(
                                    onPressed: _downloading.contains(mat.id)
                                        ? null
                                        : () => _requestDownload(mat),
                                    icon: const Icon(Icons.download, size: 16),
                                    label: Text(l10n.downloadMaterialButton),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  }(),
                    AsyncFailure<List<StudyMaterialDto>>(:final message) =>
                      ListView(
                        padding: listPadding,
                        children: [
                          ...headerWidgets,
                          SaicErrorState(
                            message: message,
                            retryLabel: l10n.retryButton,
                            onRetry: _materialsCubit.load,
                          ),
                        ],
                      ),
                    _ => const SaicSkeletonLoader(),
                  },
                );
              }(),
                AsyncFailure<StudentAcademicOverviewDto>(:final message) =>
                  ListView(
                    padding: listPadding,
                    children: [
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: _overviewCubit.load,
                      ),
                    ],
                  ),
                _ => const SaicSkeletonLoader(),
              },
            ),
          ),
        ),
      ),
    );
  }
}
