import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config/app_config.dart';
import '../core/localization/locale_cubit.dart';
import '../core/motion/saic_vector_scene.dart';
import '../core/widgets/saic_app_bar.dart';
import '../features/authentication/application/auth_bloc.dart';
import '../features/notifications/application/notifications_bloc.dart';
import '../features/notifications/application/push_notification_service.dart';
import '../l10n/app_localizations.dart';
import 'app_gate_cubit.dart';
import 'router/app_router.dart';
import 'theme/saic_theme.dart';
import 'theme/saic_tokens.dart';
import 'theme/theme_cubit.dart';

class SaicCampusApp extends StatefulWidget {
  const SaicCampusApp({super.key});

  @override
  State<SaicCampusApp> createState() => _SaicCampusAppState();
}

class _SaicCampusAppState extends State<SaicCampusApp> {
  late final GoRouter _router;
  String? _lastSyncedPushUserId;

  @override
  void initState() {
    super.initState();
    _router = createAppRouter(context.read<AuthBloc>());
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  void _handleAuthChanged(BuildContext context, AuthState next) {
    final user = next.user;
    if (next.status == AuthSessionStatus.unauthenticated || user == null) {
      _lastSyncedPushUserId = null;
      context.read<NotificationsBloc>().add(const NotificationsReset());
      return;
    }

    if (next.status == AuthSessionStatus.authenticated &&
        user.isVerified &&
        _lastSyncedPushUserId != user.id) {
      _lastSyncedPushUserId = user.id;
      final notificationsBloc = context.read<NotificationsBloc>();
      notificationsBloc.add(const NotificationsUnreadRequested());
      context.read<PushNotificationService>().initializeAndSync(
        isTeacher: user.isTeacher,
        onUnreadChanged: () {
          notificationsBloc.add(const NotificationsUnreadRequested());
          notificationsBloc.add(NotificationsListRequested(userId: user.id));
        },
        onNavigate: (route) => _router.push(route),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleCubit>().state;
    final themeMode = context.watch<ThemeCubit>().state;

    return BlocListener<AuthBloc, AuthState>(
      listener: _handleAuthChanged,
      child: MaterialApp.router(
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
        routerConfig: _router,
        builder: (context, child) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
              statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: isDark
                  ? Brightness.light
                  : Brightness.dark,
              systemNavigationBarDividerColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
            ),
            child: NotificationListener<ScrollNotification>(
              onNotification: SaicScrollMotion.handle,
              child: _SecurityGateOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SecurityGateOverlay extends StatelessWidget {
  const _SecurityGateOverlay({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gate = context.watch<AppGateCubit>().state;
    if (gate.securityReport.hasCriticalThreat) {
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
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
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

    final maintenance = gate.maintenance;
    final authUser = context.select((AuthBloc bloc) => bloc.state.user);
    final isAdminBypass = authUser != null && authUser.isAdmin;
    if (maintenance.enabled && !isAdminBypass) {
      final scheme = Theme.of(context).colorScheme;
      return Scaffold(
        body: SaicVectorCanopy(
          pose: SaicVectorPose.splash,
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (maintenance.media.isNotEmpty &&
                        maintenance.mediaType == 'image')
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Image.network(
                          AppConfig.resolveMediaUri(
                            maintenance.media,
                          ).toString(),
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stack) =>
                              const SizedBox.shrink(),
                        ),
                      ),
                    const SizedBox(height: 20),
                    _MaintenanceAnimation(
                      type: maintenance.animation,
                      color: scheme.secondary,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'SAIC CAMPUS',
                      style: TextStyle(
                        color: scheme.secondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2.0,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      maintenance.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      maintenance.message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .82),
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                    if (maintenance.eta.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Chip(
                        label: Text('Back by ${maintenance.eta}'),
                        backgroundColor: scheme.secondary.withValues(alpha: .2),
                        labelStyle: const TextStyle(color: Colors.white),
                      ),
                    ],
                    const SizedBox(height: 28),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.secondary,
                        foregroundColor: SaicPalette.charcoal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                      ),
                      onPressed: () =>
                          context.read<AppGateCubit>().refreshMaintenance(),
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

/// Built-in maintenance animation: orbit rings, pulse dot, or wave bars.
class _MaintenanceAnimation extends StatefulWidget {
  const _MaintenanceAnimation({required this.type, required this.color});

  final String type;
  final Color color;

  @override
  State<_MaintenanceAnimation> createState() => _MaintenanceAnimationState();
}

class _MaintenanceAnimationState extends State<_MaintenanceAnimation>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    if (widget.type != 'none') {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1600),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = _controller;
    if (ctrl == null) return;
    if (SaicMotion.isReduced(context)) {
      if (ctrl.isAnimating) ctrl.stop();
    } else if (!ctrl.isAnimating) {
      ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (widget.type == 'none' || ctrl == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final t = ctrl.value;
        switch (widget.type) {
          case 'pulse':
            final scale = 1 + 0.7 * (t < 0.5 ? t * 2 : (1 - t) * 2);
            return SizedBox(
              height: 56,
              child: Center(
                child: Transform.scale(
                  scale: scale,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            );
          case 'wave':
            return SizedBox(
              height: 56,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 5; i++)
                    Container(
                      width: 8,
                      height: 14 + 30 * ((t + i * 0.15) % 1),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: i.isOdd ? widget.color : Colors.white,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
            );
          default: // orbit
            return SizedBox(
              height: 64,
              child: Center(
                child: Transform.rotate(
                  angle: t * 6.28318,
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: CircularProgressIndicator(
                      strokeWidth: 4,
                      color: widget.color,
                      backgroundColor: Colors.white.withValues(alpha: .2),
                    ),
                  ),
                ),
              ),
            );
        }
      },
    );
  }
}
