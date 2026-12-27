import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/notification_dtos.dart';
import '../../../core/widgets/role_shell_scaffold.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_glass_widgets.dart';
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
  static const _academicCategories = <String>{
    'NOTICE',
    'ASSIGNMENT',
    'ATTENDANCE',
    'RESULT',
    'ROUTINE',
  };

  int _selectedFilterIndex = 0;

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

  bool _isAcademicCategory(String category) =>
      _academicCategories.contains(category.toUpperCase());

  List<AppNotificationDto> _filterItems(List<AppNotificationDto> items) {
    switch (_selectedFilterIndex) {
      case 1:
        return items.where((e) => _isAcademicCategory(e.category)).toList();
      case 2:
        return items.where((e) => !_isAcademicCategory(e.category)).toList();
      default:
        return items;
    }
  }

  Widget _buildPastelTile(String category) {
    switch (category.toUpperCase()) {
      case 'NOTICE':
        return SaicPastelIconTile.blue(icon: Icons.campaign_outlined);
      case 'ASSIGNMENT':
        return SaicPastelIconTile.amber(icon: Icons.assignment_outlined);
      case 'ATTENDANCE':
        return SaicPastelIconTile.emerald(icon: Icons.fact_check_outlined);
      case 'RESULT':
        return SaicPastelIconTile.amber(icon: Icons.emoji_events_outlined);
      case 'ROUTINE':
        return SaicPastelIconTile.violet(icon: Icons.calendar_today_outlined);
      case 'VERIFICATION':
      case 'ID_CARD':
        return SaicPastelIconTile.emerald(icon: Icons.badge_outlined);
      default:
        return SaicPastelIconTile.blue(icon: Icons.notifications_outlined);
    }
  }

  String _formatRelativeTime(DateTime createdAt) {
    final local = createdAt.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.isNegative || diff.inSeconds < 60) {
      return 'Just now';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    }
    return DateFormat.yMMMd().format(local);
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
    final bottomDockClearance =
        RoleShellScope.maybeOf(context)?.bottomDockClearance ?? 0;
    final prefsPath = widget.isTeacher
        ? '/teacher/notifications/preferences'
        : '/student/notifications/preferences';

    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (prev, curr) =>
          (prev.user?.id ?? '').isEmpty && (curr.user?.id ?? '').isNotEmpty,
      listener: (context, authState) {
        final nextUserId = authState.user?.id ?? '';
        if (nextUserId.isNotEmpty) {
          context.read<NotificationsBloc>().add(
            NotificationsListRequested(userId: nextUserId),
          );
        }
      },
      child: Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.notificationsTitle),
        actions: [
          BlocSelector<NotificationsBloc, NotificationsState, int>(
            selector: (s) => s.unreadCount,
            builder: (context, unreadCount) => unreadCount > 0
                ? TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.primary,
                    ),
                    onPressed: () {
                      if (userId.isEmpty) return;
                      context.read<NotificationsBloc>().add(
                        NotificationsAllMarkedRead(userId: userId),
                      );
                    },
                    child: Text(
                      l10n.markAllReadButton,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          IconButton(
            tooltip: l10n.notificationPreferencesTitle,
            onPressed: () => context.push(prefsPath),
            icon: Icon(Icons.tune_outlined, color: scheme.onSurface),
          ),
        ],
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
                          padding: EdgeInsets.fromLTRB(
                            SaicSpacing.md,
                            SaicSpacing.md,
                            SaicSpacing.md,
                            SaicSpacing.md + bottomDockClearance,
                          ),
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

                      final filteredItems = _filterItems(state.items);

                      return SaicLazyListView<AppNotificationDto>(
                        items: filteredItems,
                        padding: EdgeInsets.fromLTRB(
                          SaicSpacing.md,
                          SaicSpacing.xs,
                          SaicSpacing.md,
                          SaicSpacing.lg + bottomDockClearance,
                        ),
                        itemSpacing: SaicSpacing.sm,
                        headerWidgets: [
                          if (state.isFromCache)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: SaicSpacing.xs,
                              ),
                              child: SaicSurfaceCard(
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.cloud_off_outlined,
                                      size: 18,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: SaicSpacing.sm),
                                    Expanded(
                                      child: Text(l10n.offlineCachedBanner),
                                    ),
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
                          final relativeTime = _formatRelativeTime(
                            item.createdAt,
                          );

                          return SaicStaggeredEntrance(
                            index: index,
                            child: SaicSurfaceCard(
                              onTap: () => _onTapNotification(context, item),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildPastelTile(item.category),
                                  const SizedBox(width: SaicSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                item.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight: item.isRead
                                                          ? FontWeight.w600
                                                          : FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(
                                              width: SaicSpacing.xs,
                                            ),
                                            Text(
                                              relativeTime,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                            ),
                                            if (!item.isRead) ...[
                                              const SizedBox(width: 6),
                                              Semantics(
                                                label: l10n.studentUnreadLabel,
                                                child: Container(
                                                  width: 9,
                                                  height: 9,
                                                  decoration: const BoxDecoration(
                                                    color:
                                                        SaicPalette.skyPrimary,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          item.body,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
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
            ],
          ),
        ),
      ),
      ),
    );
  }
}
