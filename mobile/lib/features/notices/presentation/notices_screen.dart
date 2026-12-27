import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/api_error_helper.dart';
import '../../../core/network/download_launcher.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_glass_widgets.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_bloc.dart';
import '../../notifications/application/notifications_bloc.dart';

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key, this.isTeacher = false});

  final bool isTeacher;

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  static const _academicAudiences = <String>{
    'DEPARTMENT',
    'PROGRAM',
    'BATCH',
    'SECTION',
    'ACADEMIC',
    'FACULTY',
  };

  static const _academicKeywords = <String>[
    'exam',
    'routine',
    'class',
    'assignment',
    'result',
    'semester',
    'lab',
    'syllabus',
    'schedule',
  ];

  late final AsyncDataCubit<CachedResourceResult<List<NoticeDto>>> _cubit;
  String? _loadedUserId;
  int _selectedFilterIndex = 0;

  @override
  void initState() {
    super.initState();
    final repo = context.read<AcademicModulesRepository>();
    _cubit = AsyncDataCubit(
      () async {
        final userId = context.read<AuthBloc>().state.user?.id ?? '';
        if (widget.isTeacher) {
          final items = await repo.fetchTeacherNotices();
          return CachedResourceResult<List<NoticeDto>>(
            data: items,
            isFromCache: false,
          );
        }
        return repo.fetchStudentNoticesCached(userId);
      },
      isFromCacheResolver: (r) => r.isFromCache,
      fallbackErrorMessage: 'Unable to load notices.',
      autoLoad: false,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    if (_loadedUserId != userId) {
      _loadedUserId = userId;
      _cubit.load();
    }
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  bool _isAcademicNotice(NoticeDto notice) {
    if (_academicAudiences.contains(notice.audienceType.toUpperCase())) {
      return true;
    }
    final text = '${notice.title} ${notice.body}'.toLowerCase();
    return _academicKeywords.any(text.contains);
  }

  List<NoticeDto> _filterNotices(List<NoticeDto> notices) {
    switch (_selectedFilterIndex) {
      case 1:
        return notices.where(_isAcademicNotice).toList();
      case 2:
        return notices.where((n) => !_isAcademicNotice(n)).toList();
      default:
        return notices;
    }
  }

  SaicTone _priorityTone(String priority) {
    switch (priority.toUpperCase()) {
      case 'URGENT':
        return SaicTone.danger;
      case 'HIGH':
        return SaicTone.warning;
      case 'LOW':
        return SaicTone.neutral;
      default:
        return SaicTone.info;
    }
  }

  Widget _buildPastelTile(NoticeDto notice) {
    switch (notice.priority.toUpperCase()) {
      case 'URGENT':
        return SaicPastelIconTile.amber(icon: Icons.priority_high_rounded);
      case 'HIGH':
        return SaicPastelIconTile.amber(icon: Icons.campaign_outlined);
      case 'LOW':
        return SaicPastelIconTile.violet(icon: Icons.campaign_outlined);
      default:
        return SaicPastelIconTile.blue(icon: Icons.campaign_outlined);
    }
  }

  void _openDetail(
    BuildContext context,
    NoticeDto notice,
    AppLocalizations l10n,
  ) {
    final repo = context.read<AcademicModulesRepository>();
    final launcher = context.read<DownloadLauncher>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.9,
        builder: (scrollCtx, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(SaicSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SaicStatusChip(
                    label: notice.priority,
                    tone: _priorityTone(notice.priority),
                  ),
                  const SizedBox(width: SaicSpacing.xs),
                  SaicStatusChip(label: notice.audienceType),
                ],
              ),
              const SizedBox(height: SaicSpacing.sm),
              Text(
                notice.title,
                style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: SaicSpacing.xs),
              Text(notice.body, style: Theme.of(sheetCtx).textTheme.bodyMedium),
              if (notice.attachmentFilename != null &&
                  notice.attachmentFilename!.isNotEmpty) ...[
                const SizedBox(height: SaicSpacing.md),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final dl = await repo.fetchNoticeDownload(notice.id);
                      await launcher.launchDownload(
                        (dl['downloadUrl'] as String?) ?? '',
                      );
                    } catch (err) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              SaicApiError.message(
                                err,
                                fallback: 'Unable to open attachment.',
                              ),
                            ),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.attach_file, size: 18),
                  label: Text(
                    '${l10n.openAttachmentButton}: ${notice.attachmentFilename}',
                  ),
                ),
              ],
              const SizedBox(height: SaicSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomDockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;
    final listPadding = EdgeInsets.fromLTRB(
      SaicSpacing.md,
      SaicSpacing.xs,
      SaicSpacing.md,
      SaicSpacing.lg + bottomDockClearance,
    );

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.noticesTabLabel),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SaicSpacing.md,
                  SaicSpacing.sm,
                  SaicSpacing.md,
                  SaicSpacing.xs,
                ),
                child: SaicPillFilterBar(
                  labels: const ['All', 'Academic', 'General'],
                  selectedIndex: _selectedFilterIndex,
                  onSelected: (index) {
                    setState(() => _selectedFilterIndex = index);
                  },
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    context.read<NotificationsBloc>().add(
                      const NotificationsUnreadRequested(),
                    );
                    await _cubit.refresh();
                  },
                  child: BlocBuilder<
                    AsyncDataCubit<CachedResourceResult<List<NoticeDto>>>,
                    AsyncDataState<CachedResourceResult<List<NoticeDto>>>
                  >(
                    bloc: _cubit,
                    builder: (context, state) => switch (state) {
                      AsyncSuccess<CachedResourceResult<List<NoticeDto>>>(
                        data: final result,
                      ) =>
                        SaicLazyListView<NoticeDto>(
                          items: _filterNotices(result.data),
                          padding: listPadding,
                          itemSpacing: SaicSpacing.sm,
                          headerWidgets: [
                            if (result.isFromCache)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: SaicSpacing.xs,
                                ),
                                child: SaicSurfaceCard(
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.cloud_off_outlined,
                                        size: 16,
                                        color: scheme.primary,
                                      ),
                                      const SizedBox(width: SaicSpacing.xs),
                                      Expanded(
                                        child: Text(
                                          l10n.offlineCachedBanner,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                          emptyWidget: SaicEmptyState(
                            icon: Icons.notifications_none_outlined,
                            title: l10n.noticesEmptyTitle,
                            description: l10n.noticesEmptyBody,
                          ),
                          itemBuilder: (context, notice, index) {
                            final parsedDate = notice.publishedAtUtc != null
                                ? DateTime.tryParse(notice.publishedAtUtc!)
                                : null;
                            final published = parsedDate != null
                                ? DateFormat(
                                    'd MMM yyyy',
                                    Localizations.localeOf(
                                      context,
                                    ).languageCode,
                                  ).format(
                                    parsedDate.toUtc().add(
                                      const Duration(hours: 6),
                                    ),
                                  )
                                : '';
                            final hasAttachment =
                                notice.attachmentFilename != null &&
                                notice.attachmentFilename!.isNotEmpty;

                            return SaicStaggeredEntrance(
                              index: index,
                              child: SaicSurfaceCard(
                                onTap: () => _openDetail(context, notice, l10n),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildPastelTile(notice),
                                    const SizedBox(width: SaicSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              SaicStatusChip(
                                                label: notice.priority,
                                                tone: _priorityTone(
                                                  notice.priority,
                                                ),
                                              ),
                                              const SizedBox(
                                                width: SaicSpacing.xs,
                                              ),
                                              if (published.isNotEmpty)
                                                Expanded(
                                                  child: Text(
                                                    published,
                                                    textAlign: TextAlign.end,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(
                                            height: SaicSpacing.xs,
                                          ),
                                          Text(
                                            notice.title,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            notice.body,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                          if (hasAttachment) ...[
                                            const SizedBox(
                                              height: SaicSpacing.xs,
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: isDark
                                                    ? SaicPalette.skyPrimary
                                                          .withValues(
                                                            alpha: 0.18,
                                                          )
                                                    : SaicPalette.skySoft,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      SaicRadius.pill,
                                                    ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.attach_file_rounded,
                                                    size: 14,
                                                    color:
                                                        SaicPalette.skyPrimary,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      notice
                                                          .attachmentFilename!,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color: SaicPalette
                                                                .skyPrimary,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      AsyncFailure<CachedResourceResult<List<NoticeDto>>>(
                        :final message,
                      ) =>
                        ListView(
                          padding: listPadding,
                          children: [
                            SaicErrorState(
                              message: message,
                              retryLabel: l10n.retryButton,
                              onRetry: _cubit.load,
                            ),
                          ],
                        ),
                      _ => const SaicSkeletonLoader(),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
