import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/network/dto/notification_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../application/notifications_controller.dart';
import '../application/push_notification_service.dart';
import '../data/notifications_repository.dart';
import '../../../core/widgets/saic_app_bar.dart';

class NotificationPreferencesScreen extends ConsumerStatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  ConsumerState<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends ConsumerState<NotificationPreferencesScreen> {
  List<NotificationPreferenceDto>? _draft;
  bool _saving = false;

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

  Future<void> _updateItem(
    List<NotificationPreferenceDto> current,
    int index,
    NotificationPreferenceDto updated,
  ) async {
    final next = List<NotificationPreferenceDto>.from(current);
    next[index] = updated;
    setState(() {
      _draft = next;
      _saving = true;
    });
    try {
      final saved = await ref
          .read(notificationsRepositoryProvider)
          .updatePreferences(next);
      if (!mounted) return;
      setState(() {
        _draft = saved;
        _saving = false;
      });
      ref.invalidate(notificationPreferencesProvider);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _draft = current;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final prefsAsync = ref.watch(notificationPreferencesProvider);
    final pushState = ref.watch(pushNotificationServiceProvider).permissionState;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: SaicPageAppBar(
        title: Text(l10n.notificationPreferencesTitle),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      body: SaicLayeredBody(
        child: SafeArea(
        child: prefsAsync.when(
          loading: () => const SaicLoadingView(),
          error: (err, _) => SaicErrorState(
            message: err.toString(),
            retryLabel: l10n.retryButton,
            onRetry: () => ref.invalidate(notificationPreferencesProvider),
          ),
          data: (loaded) {
            final items = _draft ?? loaded;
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
                ] else if (pushState == PushPermissionState.notConfigured) ...[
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
                  return Padding(
                    padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                    child: SaicSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _categoryLabel(l10n, pref.category),
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: Text(l10n.inAppNotificationsLabel),
                            value: pref.inAppEnabled,
                            onChanged: (v) => _updateItem(
                              items,
                              index,
                              pref.copyWith(inAppEnabled: v),
                            ),
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: Text(l10n.pushNotificationsLabel),
                            value: pref.pushEnabled,
                            onChanged: (v) => _updateItem(
                              items,
                              index,
                              pref.copyWith(pushEnabled: v),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            );
          },
        ),
      )
      ),
    );
  }
}
