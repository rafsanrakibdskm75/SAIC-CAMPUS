import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/notification_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../application/notifications_controller.dart';
import '../data/notifications_repository.dart';
import '../../../core/widgets/saic_app_bar.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key, required this.isTeacher});

  final bool isTeacher;

  IconData _categoryIcon(String category) {
    switch (category.toUpperCase()) {
      case 'NOTICE':
        return Icons.campaign_outlined;
      case 'ASSIGNMENT':
        return Icons.assignment_outlined;
      case 'ATTENDANCE':
        return Icons.fact_check_outlined;
      case 'RESULT':
        return Icons.grade_outlined;
      case 'ROUTINE':
        return Icons.calendar_today_outlined;
      case 'VERIFICATION':
        return Icons.verified_user_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  Future<void> _onTapNotification(
    BuildContext context,
    WidgetRef ref,
    AppNotificationDto item,
  ) async {
    if (!item.isRead) {
      try {
        await ref.read(notificationsRepositoryProvider).markRead(item.id);
        ref.invalidate(notificationsListProvider);
        ref.invalidate(unreadNotificationCountProvider);
      } catch (_) {
        // Non-blocking: still allow navigation if route is valid.
      }
    }

    if (!context.mounted) return;
    if (isAllowedNotificationRoute(item.deepLinkRoute, isTeacher: isTeacher)) {
      context.push(item.deepLinkRoute!);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final listAsync = ref.watch(notificationsListProvider);
    final scheme = Theme.of(context).colorScheme;
    final prefsPath = isTeacher
        ? '/teacher/notifications/preferences'
        : '/student/notifications/preferences';

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.notificationsTitle),
        actions: [
          listAsync.maybeWhen(
            data: (data) => data.unreadCount > 0
                ? TextButton(
                    onPressed: () async {
                      try {
                        await ref
                            .read(notificationsRepositoryProvider)
                            .markAllRead();
                        ref.invalidate(notificationsListProvider);
                        ref.invalidate(unreadNotificationCountProvider);
                      } catch (err) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(err.toString())),
                          );
                        }
                      }
                    },
                    child: Text(l10n.markAllReadButton),
                  )
                : const SizedBox.shrink(),
            orElse: () => const SizedBox.shrink(),
          ),
          IconButton(
            tooltip: l10n.notificationPreferencesTitle,
            onPressed: () => context.push(prefsPath),
            icon: const Icon(Icons.tune_outlined),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(notificationsListProvider);
            ref.invalidate(unreadNotificationCountProvider);
            await ref.read(notificationsListProvider.future);
          },
          child: listAsync.when(
            loading: () => const SaicSkeletonLoader(),
            error: (err, _) => ListView(
              children: [
                SaicErrorState(
                  message: err.toString(),
                  retryLabel: l10n.retryButton,
                  onRetry: () => ref.invalidate(notificationsListProvider),
                ),
              ],
            ),
            data: (data) {
              return SaicLazyListView<AppNotificationDto>(
                items: data.items,
                headerWidgets: [
                  if (data.isFromCache)
                    Padding(
                      padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                      child: SaicSurfaceCard(
                        child: Row(
                          children: [
                            Icon(
                              Icons.cloud_off_outlined,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: SaicSpacing.sm),
                            Expanded(child: Text(l10n.offlineCachedBanner)),
                          ],
                        ),
                      ),
                    ),
                ],
                emptyWidget: SaicEmptyState(
                  icon: Icons.notifications_none_outlined,
                  title: l10n.notificationsEmptyTitle,
                  description: l10n.notificationsEmptyBody,
                ),
                itemBuilder: (context, item, index) {
                  final formattedDate = DateFormat.yMMMd().add_jm().format(
                    item.createdAt.toLocal(),
                  );

                  return SaicStaggeredEntrance(
                    index: index,
                    child: SaicSurfaceCard(
                      onTap: () => _onTapNotification(context, ref, item),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SaicIconBadge(
                            icon: _categoryIcon(item.category),
                            size: 40,
                            iconSize: 20,
                            tone: item.isRead ? SaicTone.neutral : null,
                          ),
                          const SizedBox(width: SaicSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: item.isRead
                                                ? FontWeight.w500
                                                : FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  if (!item.isRead)
                                    Icon(
                                      Icons.mark_email_unread_outlined,
                                      size: 18,
                                      color: scheme.primary,
                                      semanticLabel: l10n.studentUnreadLabel,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.body,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                formattedDate,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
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
          ),
        ),
      )
      ),
    );
  }
}
