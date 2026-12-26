import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/notification_dtos.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_lazy_list.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../authentication/application/auth_bloc.dart';
import '../application/notifications_bloc.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.isTeacher});

  final bool isTeacher;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    if (userId.isNotEmpty) {
      context.read<NotificationsBloc>().add(
        NotificationsListRequested(userId: userId),
      );
    }
  }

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

  void _onTapNotification(BuildContext context, AppNotificationDto item) {
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    if (!item.isRead && userId.isNotEmpty) {
      context.read<NotificationsBloc>().add(
        NotificationMarkedRead(id: item.id, userId: userId),
      );
    }
    if (isAllowedNotificationRoute(
      item.deepLinkRoute,
      isTeacher: widget.isTeacher,
    )) {
      context.push(item.deepLinkRoute!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final userId = context.select((AuthBloc bloc) => bloc.state.user?.id ?? '');
    final scheme = Theme.of(context).colorScheme;
    final prefsPath = widget.isTeacher
        ? '/teacher/notifications/preferences'
        : '/student/notifications/preferences';

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.notificationsTitle),
        actions: [
          BlocSelector<NotificationsBloc, NotificationsState, int>(
            selector: (s) => s.unreadCount,
            builder: (context, unreadCount) => unreadCount > 0
                ? TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: () {
                      if (userId.isEmpty) return;
                      context.read<NotificationsBloc>().add(
                        NotificationsAllMarkedRead(userId: userId),
                      );
                    },
                    child: Text(l10n.markAllReadButton),
                  )
                : const SizedBox.shrink(),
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
              final bloc = context.read<NotificationsBloc>();
              if (userId.isNotEmpty) {
                bloc.add(NotificationsListRequested(userId: userId));
                await bloc.stream.firstWhere((s) => !s.loadingList);
              }
            },
            child: BlocBuilder<NotificationsBloc, NotificationsState>(
              builder: (context, state) {
                if (state.loadingList && state.items.isEmpty) {
                  return const SaicSkeletonLoader();
                }
                if (state.listError != null && state.items.isEmpty) {
                  return ListView(
                    children: [
                      SaicErrorState(
                        message: state.listError!,
                        retryLabel: l10n.retryButton,
                        onRetry: () {
                          if (userId.isNotEmpty) {
                            context.read<NotificationsBloc>().add(
                              NotificationsListRequested(userId: userId),
                            );
                          }
                        },
                      ),
                    ],
                  );
                }

                return SaicLazyListView<AppNotificationDto>(
                  items: state.items,
                  headerWidgets: [
                    if (state.isFromCache)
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
                        onTap: () => _onTapNotification(context, item),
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
                                          semanticLabel:
                                              l10n.studentUnreadLabel,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.body,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    formattedDate,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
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
            ),
          ),
        ),
      ),
    );
  }
}
