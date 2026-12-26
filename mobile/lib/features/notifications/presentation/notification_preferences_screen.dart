import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../application/notifications_bloc.dart';
import '../application/push_notification_service.dart';

class NotificationPreferencesScreen extends StatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  State<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends State<NotificationPreferencesScreen> {
  @override
  void initState() {
    super.initState();
    context.read<NotificationsBloc>().add(
      const NotificationPreferencesRequested(),
    );
  }

  String _categoryLabel(AppLocalizations l10n, String category) {
    switch (category.toUpperCase()) {
      case 'NOTICE':
        return l10n.categoryNotice;
      case 'ASSIGNMENT':
        return l10n.categoryAssignment;
      case 'ATTENDANCE':
        return l10n.categoryAttendance;
      case 'RESULT':
        return l10n.categoryResult;
      case 'ROUTINE':
        return l10n.categoryRoutine;
      case 'VERIFICATION':
        return l10n.categoryVerification;
      default:
        return l10n.categorySystem;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pushState = context.read<PushNotificationService>().permissionState;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.notificationPreferencesTitle),
        actions: [
          BlocSelector<NotificationsBloc, NotificationsState, bool>(
            selector: (s) => s.savingPreferenceKey != null,
            builder: (context, saving) => saving
                ? const Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          child: BlocBuilder<NotificationsBloc, NotificationsState>(
            builder: (context, state) {
              if (state.loadingPreferences && state.preferences.isEmpty) {
                return const SaicLoadingView();
              }
              if (state.preferencesError != null && state.preferences.isEmpty) {
                return SaicErrorState(
                  message: state.preferencesError!,
                  retryLabel: l10n.retryButton,
                  onRetry: () => context.read<NotificationsBloc>().add(
                    const NotificationPreferencesRequested(),
                  ),
                );
              }
              final items = state.preferences;
              return ListView(
                padding: const EdgeInsets.all(SaicSpacing.md),
                children: [
                  if (pushState == PushPermissionState.denied) ...[
                    SaicSurfaceCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.notifications_off_outlined,
                            color: scheme.error,
                          ),
                          const SizedBox(width: SaicSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.pushPermissionDeniedTitle,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(l10n.pushPermissionDeniedBody),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SaicSpacing.md),
                  ] else if (pushState ==
                      PushPermissionState.notConfigured) ...[
                    SaicSurfaceCard(
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: scheme.primary),
                          const SizedBox(width: SaicSpacing.sm),
                          Expanded(child: Text(l10n.pushNotConfiguredBody)),
                        ],
                      ),
                    ),
                    const SizedBox(height: SaicSpacing.md),
                  ],
                  ...List.generate(items.length, (index) {
                    final pref = items[index];
                    return SaicStaggeredEntrance(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                        child: SaicSurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const SaicIconBadge(
                                    icon: Icons.tune_rounded,
                                    size: 36,
                                    iconSize: 18,
                                  ),
                                  const SizedBox(width: SaicSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      _categoryLabel(l10n, pref.category),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: Text(l10n.inAppNotificationsLabel),
                                value: pref.inAppEnabled,
                                onChanged: (v) =>
                                    context.read<NotificationsBloc>().add(
                                      NotificationPreferenceToggled(
                                        category: pref.category,
                                        inAppEnabled: v,
                                        pushEnabled: pref.pushEnabled,
                                        emailEnabled: pref.emailEnabled,
                                      ),
                                    ),
                              ),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: Text(l10n.pushNotificationsLabel),
                                value: pref.pushEnabled,
                                onChanged: (v) =>
                                    context.read<NotificationsBloc>().add(
                                      NotificationPreferenceToggled(
                                        category: pref.category,
                                        inAppEnabled: pref.inAppEnabled,
                                        pushEnabled: v,
                                        emailEnabled: pref.emailEnabled,
                                      ),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
