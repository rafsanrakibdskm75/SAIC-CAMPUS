import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/download_launcher.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../core/widgets/saic_form_section.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../dashboard/presentation/student_home_screen.dart';

final studentMaterialsProvider = FutureProvider<List<StudyMaterialDto>>((
  ref,
) async {
  ref.watch(authControllerProvider.select((s) => s.user?.id));
  return ref.read(academicModulesRepositoryProvider).fetchStudentMaterials();
}, retry: (retryCount, error) => null);

class StudyMaterialsScreen extends ConsumerStatefulWidget {
  const StudyMaterialsScreen({super.key});

  @override
  ConsumerState<StudyMaterialsScreen> createState() =>
      _StudyMaterialsScreenState();
}

class _StudyMaterialsScreenState extends ConsumerState<StudyMaterialsScreen> {
  String? _selectedOfferingId;
  String? _statusMessage;
  bool _statusError = false;
  final Set<String> _downloading = {};

  Future<void> _requestDownload(StudyMaterialDto item) async {
    if (_downloading.contains(item.id)) return;
    setState(() {
      _downloading.add(item.id);
      _statusMessage = null;
    });
    try {
      final result = await ref
          .read(academicModulesRepositoryProvider)
          .fetchMaterialDownload(item.id);
      final url = (result['downloadUrl'] as String?) ?? '';
      await ref.read(downloadLauncherProvider).launchDownload(url);
      if (!mounted) return;
      final filename = (result['filename'] as String?) ?? item.originalFilename;
      setState(() {
        _statusMessage = filename;
        _statusError = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _statusMessage = err.toString();
        _statusError = true;
      });
    } finally {
      if (mounted) setState(() => _downloading.remove(item.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final overviewAsync = ref.watch(studentOverviewProvider);
    final materialsAsync = ref.watch(studentMaterialsProvider);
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
        fullName: authState.user?.fullName,
        avatarUrl: authState.user?.avatarUrl,
        onNotificationsPressed: () => context.go('/student/notices'),
        onProfilePressed: () =>
            RoleShellScope.maybeOf(context)?.openProfileDrawer?.call(),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(studentOverviewProvider);
              ref.invalidate(studentMaterialsProvider);
              await ref.read(studentOverviewProvider.future);
              await ref.read(studentMaterialsProvider.future);
            },
            child: overviewAsync.when(
              data: (overview) {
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

                return materialsAsync.when(
                  data: (materials) {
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
                  },
                  loading: () => const SaicSkeletonLoader(),
                  error: (err, _) => ListView(
                    padding: listPadding,
                    children: [
                      ...headerWidgets,
                      SaicErrorState(
                        message: err.toString(),
                        retryLabel: l10n.retryButton,
                        onRetry: () => ref.invalidate(studentMaterialsProvider),
                      ),
                    ],
                  ),
                );
              },
              loading: () => const SaicSkeletonLoader(),
              error: (err, _) => ListView(
                padding: listPadding,
                children: [
                  SaicErrorState(
                    message: err.toString(),
                    retryLabel: l10n.retryButton,
                    onRetry: () => ref.invalidate(studentOverviewProvider),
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
