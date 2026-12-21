import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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
import '../../../l10n/app_localizations.dart';
import '../../academic_modules/data/academic_modules_repository.dart';
import '../../authentication/application/auth_controller.dart';
import '../../notifications/application/notifications_controller.dart';

final studentNoticesProvider =
    FutureProvider<CachedResourceResult<List<NoticeDto>>>((ref) async {
      final userId = ref.watch(
        authControllerProvider.select((s) => s.user?.id),
      );
      return ref
          .read(academicModulesRepositoryProvider)
          .fetchStudentNoticesCached(userId ?? '');
    }, retry: (retryCount, error) => null);

final staffNoticesProvider =
    FutureProvider<CachedResourceResult<List<NoticeDto>>>((ref) async {
      ref.watch(authControllerProvider.select((s) => s.user?.id));
      final items = await ref
          .read(academicModulesRepositoryProvider)
          .fetchTeacherNotices();
      return CachedResourceResult<List<NoticeDto>>(
        data: items,
        isFromCache: false,
      );
    }, retry: (retryCount, error) => null);

class NoticesScreen extends ConsumerWidget {
  const NoticesScreen({super.key, this.isTeacher = false});

  final bool isTeacher;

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
    WidgetRef ref,
    NoticeDto notice,
    AppLocalizations l10n,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => Padding(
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
              style: Theme.of(sheetCtx).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: SaicSpacing.xs),
            Text(notice.body, style: Theme.of(sheetCtx).textTheme.bodyMedium),
            if (notice.attachmentFilename != null &&
                notice.attachmentFilename!.isNotEmpty) ...[
              const SizedBox(height: SaicSpacing.md),
              OutlinedButton.icon(
                onPressed: () async {
                  try {
                    final dl = await ref
                        .read(academicModulesRepositoryProvider)
                        .fetchNoticeDownload(notice.id);
                    await ref
                        .read(downloadLauncherProvider)
                        .launchDownload((dl['downloadUrl'] as String?) ?? '');
                  } catch (err) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(err.toString())));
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
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final activeProvider = isTeacher
        ? staffNoticesProvider
        : studentNoticesProvider;
    final noticesAsync = ref.watch(activeProvider);
    final unreadCount = ref.watch(unreadNotificationCountProvider).value ?? 0;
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
        fullName: authState.user?.fullName,
        avatarUrl: authState.user?.avatarUrl,
        unreadNotificationsCount: unreadCount,
        onNotificationsPressed: () => context.push(
          isTeacher ? '/teacher/notifications' : '/student/notifications',
        ),
        onProfilePressed: isTeacher
            ? () => context.go('/teacher/profile')
            : () => RoleShellScope.maybeOf(context)?.openProfileDrawer?.call(),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(unreadNotificationCountProvider);
              ref.invalidate(activeProvider);
              await ref.read(activeProvider.future);
            },
            child: noticesAsync.when(
              data: (result) {
                final notices = result.data;
                return SaicLazyListView<NoticeDto>(
                  items: notices,
                  padding: listPadding,
                  itemSpacing: SaicSpacing.xs,
                  headerWidgets: [
                    if (result.isFromCache)
                      Padding(
                        padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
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
                        onTap: () => _openDetail(context, ref, notice, l10n),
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
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    notice.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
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
                );
              },
              loading: () => const SaicSkeletonLoader(),
              error: (err, _) => ListView(
                padding: listPadding,
                children: [
                  SaicErrorState(
                    message: err.toString(),
                    retryLabel: l10n.retryButton,
                    onRetry: () => ref.invalidate(activeProvider),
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
