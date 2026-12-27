import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/saic_tokens.dart';
import '../../core/motion/saic_route_transitions.dart';
import '../../core/network/dto/auth_dtos.dart';
import '../../core/widgets/role_shell_scaffold.dart';
import '../../features/academics/presentation/teacher_directory_screen.dart';
import '../../features/assignments/presentation/student_assignments_screen.dart';
import '../../features/attendance/presentation/student_attendance_screen.dart';
import '../../features/authentication/application/auth_bloc.dart';
import '../../features/authentication/presentation/account_security_screen.dart';
import '../../features/authentication/presentation/forgot_reset_password_screen.dart';
import '../../features/authentication/presentation/login_screen.dart';
import '../../features/authentication/presentation/splash_screen.dart';
import '../../features/authentication/presentation/student_registration_screen.dart';
import '../../features/authentication/presentation/teacher_pending_screen.dart';
import '../../features/authentication/presentation/teacher_registration_screen.dart';
import '../../features/authentication/presentation/verification_status_screen.dart';
import '../../features/blueprint/presentation/admin_blueprint_screens.dart';
import '../../features/blueprint/presentation/teacher_blueprint_screens.dart';
import '../../features/campus_services/presentation/student_fees_screen.dart';
import '../../features/campus_services/presentation/student_library_screen.dart';
import '../../features/campus_services/presentation/student_requests_screen.dart';
import '../../features/campus_services/presentation/student_transport_screen.dart';
import '../../features/dashboard/presentation/student_home_screen.dart';
import '../../features/messages/presentation/messages_screen.dart';
import '../../features/notices/presentation/notices_screen.dart';
import '../../features/notifications/presentation/notification_preferences_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/profile/presentation/digital_id_card_screen.dart';
import '../../features/profile/presentation/edit_profile_request_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/student_profile_drawer.dart';
import '../../features/resources/presentation/study_materials_screen.dart';
import '../../features/results/presentation/student_exam_schedule_screen.dart';
import '../../features/results/presentation/student_results_screen.dart';
import '../../features/routine/presentation/routine_screen.dart';
import '../../features/teacher/presentation/guide_students_screen.dart';
import '../../features/teacher/presentation/teacher_assignments_screen.dart';
import '../../features/teacher/presentation/teacher_classes_screen.dart';
import '../../features/teacher/presentation/teacher_exams_screen.dart';
import '../../features/teacher/presentation/teacher_home_screen.dart';
import '../../features/teacher/presentation/teacher_materials_screen.dart';
import '../../l10n/app_localizations.dart';

class _GoRouterRefreshStream extends ChangeNotifier {
  _GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

GoRouter createAppRouter(AuthBloc authBloc) {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  final refreshListenable = _GoRouterRefreshStream(authBloc.stream);

  var lastCanopyOrigin = SaicCanopyOrigin.splash;
  LocalKey? lastPageKey;
  var lastResolvedFrom = SaicCanopyOrigin.splash;

  SaicCanopyOrigin resolveOrigin(LocalKey pageKey, SaicCanopyOrigin next) {
    if (pageKey == lastPageKey) {
      return lastResolvedFrom;
    }
    final from = lastCanopyOrigin;
    lastPageKey = pageKey;
    lastResolvedFrom = from;
    lastCanopyOrigin = next;
    return from;
  }

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = authBloc.state;
      final location = state.matchedLocation;

      if (authState.status == AuthSessionStatus.initializing) {
        return location == '/splash' ? null : '/splash';
      }

      final isPublicRoute =
          location == '/login' ||
          location == '/register' ||
          location == '/register-teacher' ||
          location == '/forgot-password';

      if (authState.status == AuthSessionStatus.unauthenticated ||
          authState.user == null) {
        return isPublicRoute ? null : '/login';
      }

      final user = authState.user!;

      // Teachers and students use separate unverified-state routes so that an
      // INCOMPLETE/unverified teacher is never sent to the student-only
      // /verification-status screen (which calls GET /verification/status and
      // returns 404 for accounts with no student profile).
      if (user.isAdmin) {
        final isSuperOnlyRoute =
            location.startsWith('/admin/campuses') ||
            location.startsWith('/admin/users') ||
            location.startsWith('/admin/roles') ||
            location.startsWith('/admin/system');
        if (isSuperOnlyRoute && !user.isSuperAdmin) {
          return '/admin';
        }
        return location.startsWith('/admin') ? null : '/admin';
      }

      if (user.isTeacher) {
        if (!user.isVerified) {
          return location == '/teacher-pending' ? null : '/teacher-pending';
        }
        return location.startsWith('/teacher') && location != '/teacher-pending'
            ? null
            : '/teacher';
      }

      if (!user.isVerified) {
        return location == '/verification-status'
            ? null
            : '/verification-status';
      }

      return location.startsWith('/student') ? null : '/student';
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) {
          lastCanopyOrigin = SaicCanopyOrigin.splash;
          return const SplashScreen();
        },
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) {
          final origin = resolveOrigin(state.pageKey, SaicCanopyOrigin.login);
          if (origin == SaicCanopyOrigin.splash) {
            return CustomTransitionPage<void>(
              key: state.pageKey,
              transitionDuration: const Duration(milliseconds: 520),
              reverseTransitionDuration: const Duration(milliseconds: 300),
              child: const LoginScreen(),
              transitionsBuilder:
                  (context, animation, secondaryAnimation, child) {
                    if (SaicMotion.isReduced(context)) return child;
                    return FadeTransition(
                      opacity: CurvedAnimation(
                        parent: animation,
                        curve: const Interval(0.0, 0.60, curve: Curves.easeOut),
                      ),
                      child: child,
                    );
                  },
            );
          }
          return SaicRouteTransitions.canopyMorph(
            state: state,
            from: origin,
            to: SaicCanopyOrigin.login,
            duration: const Duration(milliseconds: 420),
            child: const LoginScreen(),
          );
        },
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (context, state) => SaicRouteTransitions.canopyMorph(
          state: state,
          from: resolveOrigin(state.pageKey, SaicCanopyOrigin.compact),
          to: SaicCanopyOrigin.compact,
          duration: SaicMotion.emphasized,
          child: const StudentRegistrationScreen(),
        ),
      ),
      GoRoute(
        path: '/register-teacher',
        pageBuilder: (context, state) => SaicRouteTransitions.canopyMorph(
          state: state,
          from: resolveOrigin(state.pageKey, SaicCanopyOrigin.compact),
          to: SaicCanopyOrigin.compact,
          duration: SaicMotion.emphasized,
          child: const TeacherRegistrationScreen(),
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        pageBuilder: (context, state) => SaicRouteTransitions.layeredPush(
          state: state,
          child: const ForgotResetPasswordScreen(),
        ),
      ),
      GoRoute(
        path: '/verification-status',
        pageBuilder: (context, state) => SaicRouteTransitions.canopyMorph(
          state: state,
          from: resolveOrigin(state.pageKey, SaicCanopyOrigin.compact),
          to: SaicCanopyOrigin.compact,
          duration: SaicMotion.emphasized,
          child: const VerificationStatusScreen(),
        ),
      ),
      GoRoute(
        path: '/teacher-pending',
        pageBuilder: (context, state) => SaicRouteTransitions.canopyMorph(
          state: state,
          from: resolveOrigin(state.pageKey, SaicCanopyOrigin.compact),
          to: SaicCanopyOrigin.compact,
          duration: SaicMotion.emphasized,
          child: const TeacherPendingScreen(),
        ),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, navigationShell) {
          final l10n = AppLocalizations.of(context)!;
          return SaicRouteTransitions.canopyMorph(
            state: state,
            from: resolveOrigin(state.pageKey, SaicCanopyOrigin.portal),
            to: SaicCanopyOrigin.portal,
            child: BlocSelector<AuthBloc, AuthState, UserSummaryDto?>(
              selector: (state) => state.user,
              builder: (context, user) {
                return RoleShellScaffold(
                  navigationShell: navigationShell,
                  profileDrawer: user == null
                      ? null
                      : StudentProfileDrawer(
                          user: user,
                          onProfilePressed: () =>
                              context.push('/student/profile'),
                          onDigitalIdPressed: () =>
                              context.push('/student/id-card'),
                          onSecurityPressed: () =>
                              context.push('/student/security'),
                        ),
                  centerAction: RoleCenterAction(
                    icon: Icons.school_rounded,
                    tooltip: l10n.routineTabLabel,
                    onTap: () => context.push('/student/routine'),
                  ),
                  destinations: [
                    RoleDestination(
                      icon: Icons.home_outlined,
                      selectedIcon: Icons.home_rounded,
                      label: l10n.homeTabLabel,
                    ),
                    RoleDestination(
                      icon: Icons.menu_book_outlined,
                      selectedIcon: Icons.menu_book_rounded,
                      label: l10n.academicsTabLabel,
                    ),
                    RoleDestination(
                      icon: Icons.notifications_none_rounded,
                      selectedIcon: Icons.notifications_rounded,
                      label: l10n.noticesTabLabel,
                    ),
                    RoleDestination(
                      icon: Icons.settings_outlined,
                      selectedIcon: Icons.settings_rounded,
                      label: l10n.settingsTabLabel,
                    ),
                  ],
                  glassNavigation: true,
                );
              },
            ),
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/student',
                builder: (context, state) => const StudentHomeScreen(),
                routes: [
                  GoRoute(
                    path: 'routine',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const RoutineScreen(isTeacher: false),
                        ),
                  ),
                  GoRoute(
                    path: 'attendance',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentAttendanceScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'assignments',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentAssignmentsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'results',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentResultsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'exams',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentExamScheduleScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'teachers',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const TeacherDirectoryScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'messages',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const MessagesScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'security',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const AccountSecurityScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'profile',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const ProfileScreen(isTeacher: false),
                        ),
                  ),
                  GoRoute(
                    path: 'edit-profile',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const EditProfileRequestScreen(
                            isTeacher: false,
                          ),
                        ),
                  ),
                  GoRoute(
                    path: 'id-card',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const DigitalIdCardScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'fees',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentFeesScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'library',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentLibraryScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'transport',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentTransportScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'requests',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentRequestsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'notifications',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const NotificationsScreen(isTeacher: false),
                        ),
                    routes: [
                      GoRoute(
                        path: 'preferences',
                        parentNavigatorKey: rootNavigatorKey,
                        pageBuilder: (context, state) =>
                            SaicRouteTransitions.layeredPush(
                              state: state,
                              child: const NotificationPreferencesScreen(),
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/student/materials',
                builder: (context, state) => const StudyMaterialsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/student/notices',
                builder: (context, state) => const NoticesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/student/settings',
                builder: (context, state) =>
                    const ProfileScreen(isTeacher: false),
              ),
            ],
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, navigationShell) {
          final l10n = AppLocalizations.of(context)!;
          return SaicRouteTransitions.canopyMorph(
            state: state,
            from: resolveOrigin(state.pageKey, SaicCanopyOrigin.portal),
            to: SaicCanopyOrigin.portal,
            child: RoleShellScaffold(
              navigationShell: navigationShell,
              centerAction: RoleCenterAction(
                icon: Icons.school_rounded,
                tooltip: l10n.routineTabLabel,
                onTap: () => context.push('/teacher/routine'),
              ),
              destinations: [
                RoleDestination(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  label: l10n.homeTabLabel,
                ),
                RoleDestination(
                  icon: Icons.class_outlined,
                  selectedIcon: Icons.class_rounded,
                  label: l10n.classesTabLabel,
                ),
                RoleDestination(
                  icon: Icons.notifications_none_rounded,
                  selectedIcon: Icons.notifications_rounded,
                  label: l10n.noticesTabLabel,
                ),
                RoleDestination(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings_rounded,
                  label: l10n.settingsTabLabel,
                ),
              ],
              glassNavigation: true,
            ),
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/teacher',
                builder: (context, state) => const TeacherHomeScreen(),
                routes: [
                  GoRoute(
                    path: 'exams',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const TeacherExamsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'materials',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const TeacherMaterialsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'assignments',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const TeacherAssignmentsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'guide-students',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const GuideStudentsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'routine',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const RoutineScreen(isTeacher: true),
                        ),
                  ),
                  GoRoute(
                    path: 'attendance',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const TeacherAttendanceScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'marks',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const TeacherMarksScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'leave',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const TeacherLeaveScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'messages',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const MessagesScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'security',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const AccountSecurityScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'id-card',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const DigitalIdCardScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'edit-profile',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const EditProfileRequestScreen(
                            isTeacher: true,
                          ),
                        ),
                  ),
                  GoRoute(
                    path: 'fees',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentFeesScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'library',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentLibraryScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'transport',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentTransportScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'requests',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const StudentRequestsScreen(),
                        ),
                  ),
                  GoRoute(
                    path: 'notifications',
                    parentNavigatorKey: rootNavigatorKey,
                    pageBuilder: (context, state) =>
                        SaicRouteTransitions.layeredPush(
                          state: state,
                          child: const NotificationsScreen(isTeacher: true),
                        ),
                    routes: [
                      GoRoute(
                        path: 'preferences',
                        parentNavigatorKey: rootNavigatorKey,
                        pageBuilder: (context, state) =>
                            SaicRouteTransitions.layeredPush(
                              state: state,
                              child: const NotificationPreferencesScreen(),
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/teacher/classes',
                builder: (context, state) => const TeacherClassesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/teacher/notices',
                builder: (context, state) =>
                    const NoticesScreen(isTeacher: true),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/teacher/profile',
                builder: (context, state) =>
                    const ProfileScreen(isTeacher: true),
              ),
            ],
          ),
        ],
      ),

      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminHomeScreen(),
        routes: [
          GoRoute(
            path: 'verifications',
            builder: (context, state) => const AdminVerificationsScreen(),
          ),
          GoRoute(
            path: 'fees',
            builder: (context, state) => const AdminFeesScreen(),
          ),
          GoRoute(
            path: 'library',
            builder: (context, state) => const AdminLibraryScreen(),
            routes: [
              GoRoute(
                path: 'issues',
                builder: (context, state) => const AdminLibraryIssuesScreen(),
              ),
            ],
          ),
          GoRoute(
            path: 'transport',
            builder: (context, state) => const AdminTransportScreen(),
          ),
          GoRoute(
            path: 'leave',
            builder: (context, state) => const AdminLeaveScreen(),
          ),
          GoRoute(
            path: 'corrections',
            builder: (context, state) => const AdminCorrectionsScreen(),
          ),
          GoRoute(
            path: 'reports',
            builder: (context, state) => const AdminReportsScreen(),
          ),
          GoRoute(
            path: 'maintenance',
            builder: (context, state) => const AdminMaintenanceScreen(),
          ),
          GoRoute(
            path: 'campuses',
            builder: (context, state) => const SuperCampusesScreen(),
          ),
          GoRoute(
            path: 'users',
            builder: (context, state) => const SuperUsersScreen(),
          ),
          GoRoute(
            path: 'roles',
            builder: (context, state) => const SuperRolesScreen(),
          ),
          GoRoute(
            path: 'system',
            builder: (context, state) => const SuperSystemScreen(),
          ),
        ],
      ),
    ],
  );
}
