import 'package:flutter_bloc/flutter_bloc.dart';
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
import '../../../core/widgets/saic_glass_widgets.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/data/auth_repository.dart';

class StudyMaterialsScreen extends StatefulWidget {
  const StudyMaterialsScreen({super.key});

  @override
  State<StudyMaterialsScreen> createState() => _StudyMaterialsScreenState();
}

class _StudyMaterialsScreenState extends State<StudyMaterialsScreen> {
  late final AsyncDataCubit<StudentAcademicOverviewDto> _overviewCubit;
  late final AsyncDataCubit<List<StudyMaterialDto>> _materialsCubit;
  int _filterIndex = 0; // 0 = All, 1 = Courses, 2 = Materials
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

  Future<void> _refreshAll() =>
      Future.wait([_overviewCubit.refresh(), _materialsCubit.refresh()]);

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

  SaicPastelIconTile _tileForIndex(int index, IconData icon) {
    return switch (index % 4) {
      0 => SaicPastelIconTile.amber(icon: icon),
      1 => SaicPastelIconTile.emerald(icon: icon),
      2 => SaicPastelIconTile.blue(icon: icon),
      _ => SaicPastelIconTile.violet(icon: icon),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bottomDockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;
    final listPadding = EdgeInsets.fromLTRB(
      SaicSpacing.md,
      SaicSpacing.sm,
      SaicSpacing.md,
      SaicSpacing.md + bottomDockClearance,
    );

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.studyMaterialsTitle),
        actions: [
          IconButton(
            tooltip: l10n.retryButton,
            onPressed: _refreshAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refreshAll,
            child: BlocBuilder<
              AsyncDataCubit<StudentAcademicOverviewDto>,
              AsyncDataState<StudentAcademicOverviewDto>
            >(
              bloc: _overviewCubit,
              builder: (context, overviewState) => switch (overviewState) {
                AsyncSuccess<StudentAcademicOverviewDto>(
                  data: final overview,
                ) =>
                  BlocBuilder<
                    AsyncDataCubit<List<StudyMaterialDto>>,
                    AsyncDataState<List<StudyMaterialDto>>
                  >(
                    bloc: _materialsCubit,
                    builder: (context, matState) => switch (matState) {
                      AsyncSuccess<List<StudyMaterialDto>>(
                        data: final materials,
                      ) =>
                        _buildContent(
                          context: context,
                          l10n: l10n,
                          overview: overview,
                          materials: materials,
                          listPadding: listPadding,
                        ),
                      AsyncFailure<List<StudyMaterialDto>>(:final message) =>
                        ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: listPadding,
                          children: [
                            _CoursesHeroBanner(
                              coursesCount: overview.subjectOfferings.length,
                            ),
                            const SizedBox(height: SaicSpacing.md),
                            SaicErrorState(
                              message: message,
                              retryLabel: l10n.retryButton,
                              onRetry: _materialsCubit.load,
                            ),
                          ],
                        ),
                      _ => const SaicSkeletonLoader(),
                    },
                  ),
                AsyncFailure<StudentAcademicOverviewDto>(:final message) =>
                  ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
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

  Widget _buildContent({
    required BuildContext context,
    required AppLocalizations l10n,
    required StudentAcademicOverviewDto overview,
    required List<StudyMaterialDto> materials,
    required EdgeInsets listPadding,
  }) {
    final offerings = overview.subjectOfferings;
    final activeSelection = offerings.any((o) => o.id == _selectedOfferingId)
        ? _selectedOfferingId
        : null;

    final filteredMaterials = activeSelection == null
        ? materials
        : materials
              .where((m) => m.subjectOfferingId == activeSelection)
              .toList();

    final filteredOfferings = activeSelection == null
        ? offerings
        : offerings.where((o) => o.id == activeSelection).toList();

    final showCourses = _filterIndex == 0 || _filterIndex == 1;
    final showMaterials = _filterIndex == 0 || _filterIndex == 2;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: listPadding,
      children: [
        _CoursesHeroBanner(coursesCount: offerings.length),
        const SizedBox(height: SaicSpacing.md),

        if (_statusMessage != null) ...[
          SaicInlineFeedback(
            message: _statusMessage!,
            tone: _statusError ? SaicTone.danger : SaicTone.info,
          ),
          const SizedBox(height: SaicSpacing.sm),
        ],

        SaicPillFilterBar(
          labels: const ['All', 'Courses', 'Materials'],
          selectedIndex: _filterIndex,
          onSelected: (index) => setState(() => _filterIndex = index),
        ),

        if (offerings.isNotEmpty && _filterIndex != 1) ...[
          const SizedBox(height: SaicSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l10n.allSubjectsFilter),
                  selected: activeSelection == null,
                  onSelected: (_) => setState(() => _selectedOfferingId = null),
                ),
                ...offerings.map(
                  (o) => Padding(
                    padding: const EdgeInsets.only(left: SaicSpacing.xs),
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
        ],
        const SizedBox(height: SaicSpacing.md),

        if (showCourses && filteredOfferings.isNotEmpty) ...[
          SaicSectionHeader(title: l10n.enrolledSubjectsTitle),
          const SizedBox(height: SaicSpacing.xs),
          for (var i = 0; i < filteredOfferings.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
              child: SaicStaggeredEntrance(
                index: i,
                child: _CourseCard(
                  offering: filteredOfferings[i],
                  meta: [
                    if (overview.sectionName.isNotEmpty) overview.sectionName,
                    if (overview.termName.isNotEmpty) overview.termName,
                  ].join(' • '),
                  iconTile: _tileForIndex(i, Icons.menu_book_rounded),
                  onTap: () => setState(() {
                    _selectedOfferingId = filteredOfferings[i].id;
                    _filterIndex = 2;
                  }),
                ),
              ),
            ),
          if (showMaterials) const SizedBox(height: SaicSpacing.sm),
        ],

        if (showMaterials) ...[
          SaicSectionHeader(title: l10n.studyMaterialsTitle),
          const SizedBox(height: SaicSpacing.xs),
          if (filteredMaterials.isEmpty)
            SaicEmptyState(
              icon: Icons.folder_open_outlined,
              title: l10n.materialsEmptyTitle,
              description: l10n.materialsEmptyBody,
            )
          else
            for (var i = 0; i < filteredMaterials.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
                child: SaicStaggeredEntrance(
                  index: i,
                  child: _MaterialCard(
                    material: filteredMaterials[i],
                    iconTile: _tileForIndex(i, Icons.description_outlined),
                    isDownloading: _downloading.contains(
                      filteredMaterials[i].id,
                    ),
                    downloadLabel: l10n.downloadMaterialButton,
                    onDownload: () => _requestDownload(filteredMaterials[i]),
                  ),
                ),
              ),
        ],

        const SizedBox(height: SaicSpacing.sm),
        _BottomCoursesSummaryStrip(
          coursesCount: offerings.length,
          materialsCount: materials.length,
        ),
      ],
    );
  }
}

class _CoursesHeroBanner extends StatelessWidget {
  const _CoursesHeroBanner({required this.coursesCount});

  final int coursesCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A78E8), Color(0xFF38A3F1)],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A78E8).withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your Academic Journey\nStarts Here',
                  style: textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '$coursesCount active courses this semester',
                  style: textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
            child: const Icon(
              Icons.school_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
        ],
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.offering,
    required this.meta,
    required this.iconTile,
    required this.onTap,
  });

  final StudentSubjectOfferingDto offering;
  final String meta;
  final SaicPastelIconTile iconTile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? SaicSurfaceColors.darkContent : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? scheme.outlineVariant : SaicPalette.iceBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.20)
                : SaicPalette.skyPrimary.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                iconTile,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offering.subjectName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark
                              ? scheme.onSurface
                              : SaicPalette.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        meta.isEmpty
                            ? offering.subjectCode
                            : '${offering.subjectCode} • $meta',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MaterialCard extends StatelessWidget {
  const _MaterialCard({
    required this.material,
    required this.iconTile,
    required this.isDownloading,
    required this.downloadLabel,
    required this.onDownload,
  });

  final StudyMaterialDto material;
  final SaicPastelIconTile iconTile;
  final bool isDownloading;
  final String downloadLabel;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final sizeKb = (material.sizeBytes / 1024).ceil();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? SaicSurfaceColors.darkContent : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? scheme.outlineVariant : SaicPalette.iceBorder,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.20)
                : SaicPalette.skyPrimary.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          iconTile,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  material.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isDark ? scheme.onSurface : SaicPalette.inkPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${material.subjectCode} • ${material.originalFilename} • $sizeKb KB',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (material.description != null &&
                    material.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    material.description!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: downloadLabel,
            child: IconButton.filledTonal(
              onPressed: isDownloading ? null : onDownload,
              icon: isDownloading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomCoursesSummaryStrip extends StatelessWidget {
  const _BottomCoursesSummaryStrip({
    required this.coursesCount,
    required this.materialsCount,
  });

  final int coursesCount;
  final int materialsCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? SaicSurfaceColors.darkContent
            : SaicPalette.skySoft.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? scheme.outlineVariant
              : SaicPalette.skyPrimary.withValues(alpha: 0.16),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              'Total Courses: $coursesCount This Semester',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: isDark ? scheme.onSurface : SaicPalette.inkPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$materialsCount Materials',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
