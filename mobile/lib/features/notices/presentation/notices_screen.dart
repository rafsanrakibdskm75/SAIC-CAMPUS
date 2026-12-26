import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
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
  late final AsyncDataCubit<CachedResourceResult<List<NoticeDto>>> _cubit;
  String? _loadedUserId;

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
        title: l10n.noticesTitle,
        fullName: user?.fullName,
        avatarUrl: user?.avatarUrl,
        unreadNotificationsCount: unreadCount,
        onNotificationsPressed: () => context.push(
          widget.isTeacher ? '/teacher/notifications' : '/student/notifications',
        ),
        onProfilePressed: widget.isTeacher
            ? () => context.go('/teacher/profile')
            : () => RoleShellScope.maybeOf(context)?.openProfileDrawer?.call(),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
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
                    items: result.data,
                    padding: listPadding,
                    itemSpacing: SaicSpacing.xs,
                    headerWidgets: [
                      if (result.isFromCache)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: SaicSpacing.xs,
                          ),
                          child: SaicSurfaceCard(
                            child: Row(
                              children: [
                                const Icon(Icons.cloud_off_outlined, size: 16),
                                const SizedBox(width: SaicSpacing.xs),
                                Expanded(
                                  child: Text(
                                    l10n.offlineCachedBanner,
                                    style: Theme.of(context).textTheme.bodySmall,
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
                              Localizations.localeOf(context).languageCode,
                            ).format(
                              parsedDate.toUtc().add(const Duration(hours: 6)),
                            )
                          : '';
                      return SaicStaggeredEntrance(
                        index: index,
                        child: SaicSurfaceCard(
                          onTap: () => _openDetail(context, notice, l10n),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SaicIconBadge(
                                icon: Icons.campaign_outlined,
                                tone: _priorityTone(notice.priority),
                              ),
                              const SizedBox(width: SaicSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: SaicSpacing.xs,
                                      runSpacing: SaicSpacing.xxs,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        SaicStatusChip(
                                          label: notice.priority,
                                          tone: _priorityTone(notice.priority),
                                        ),
                                        SaicStatusChip(
                                          label: notice.audienceType,
                                        ),
                                        if (published.isNotEmpty)
                                          Text(
                                            published,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall,
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: SaicSpacing.xs),
                                    Text(
                                      notice.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      notice.body,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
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
      ),
    );
  }
}
