import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/localization/locale_controller.dart';
import '../core/network/dio_client.dart';
import '../core/security/app_security_service.dart';
import '../core/widgets/saic_app_bar.dart';
import '../features/authentication/application/auth_controller.dart';
import '../features/notifications/application/notifications_controller.dart';
import '../features/notifications/application/push_notification_service.dart';
import '../l10n/app_localizations.dart';
import 'router/app_router.dart';
import 'theme/saic_theme.dart';
import 'theme/theme_controller.dart';

class SaicCampusApp extends ConsumerWidget {
  const SaicCampusApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeControllerProvider);

    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      final user = next.user;
      if (next.status == AuthSessionStatus.authenticated &&
          user != null &&
          user.isVerified &&
          prev?.user?.id != user.id) {
        ref
            .read(pushNotificationServiceProvider)
            .initializeAndSync(
              isTeacher: user.isTeacher,
              onUnreadChanged: () {
                ref.invalidate(unreadNotificationCountProvider);
                ref.invalidate(notificationsListProvider);
              },
              onNavigate: (route) => router.push(route),
            );
      }
    });

    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      theme: SaicTheme.light(),
      darkTheme: SaicTheme.dark(),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      routerConfig: router,
      builder: (context, child) {
        return NotificationListener<ScrollNotification>(
          onNotification: SaicScrollMotion.handle,
          child: _SecurityGateOverlay(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}

class MaintenanceStatus {
  const MaintenanceStatus({required this.enabled, required this.message});

  final bool enabled;
  final String message;

  static const MaintenanceStatus inactive = MaintenanceStatus(
    enabled: false,
    message: '',
  );
}

final maintenanceStatusProvider = FutureProvider<MaintenanceStatus>((
  ref,
) async {
  try {
    final dio = ref.read(dioProvider);
    final res = await dio.get<Map<String, dynamic>>('/settings/public');
    final data = res.data?['data'] as Map<String, dynamic>?;
    if (data != null && data['maintenanceMode'] == true) {
      return MaintenanceStatus(
        enabled: true,
        message: (data['maintenanceMessage'] as String?) ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.',
      );
    }
  } catch (_) {
    // Non-blocking: if offline or unreachable, keep app usable with cached data.
  }
  return MaintenanceStatus.inactive;
}, retry: (retryCount, error) => null);

class _SecurityGateOverlay extends ConsumerWidget {
  const _SecurityGateOverlay({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(appSecurityReportProvider).asData?.value;
    if (report != null && report.hasCriticalThreat) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.gpp_bad_outlined,
                    size: 56,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Security Integrity Check Failed',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'This build cannot run in an untrusted or modified environment. '
                    'Please reinstall SAIC CAMPUS from an official source.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final maintenance = ref.watch(maintenanceStatusProvider).asData?.value;
    final authUser = ref.watch(authControllerProvider.select((s) => s.user));
    final isAdminBypass = authUser != null && authUser.isAdmin;
    if (maintenance != null && maintenance.enabled && !isAdminBypass) {
      return Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF667C3B), Color(0xFF465728), Color(0xFF2F3C1A)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: const Color(0x33FEC868),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Icon(
                        Icons.construction_rounded,
                        size: 42,
                        color: Color(0xFFFEC868),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'SAIC CAMPUS',
                      style: TextStyle(
                        color: Color(0xFFFEC868),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2.0,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Scheduled Maintenance',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      maintenance.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFFE2E8D5),
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFEC868),
                        foregroundColor: const Color(0xFF2F3C1A),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                      ),
                      onPressed: () =>
                          ref.invalidate(maintenanceStatusProvider),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text(
                        'Check Again',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return child;
  }
}
