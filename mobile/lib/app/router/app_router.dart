import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/role_shell_scaffold.dart';
import '../../features/academics/presentation/teacher_directory_screen.dart';
import '../../features/assignments/presentation/student_assignments_screen.dart';
import '../../features/attendance/presentation/student_attendance_screen.dart';
import '../../features/authentication/application/auth_controller.dart';
import '../../features/authentication/presentation/account_security_screen.dart';
import '../../features/authentication/presentation/forgot_reset_password_screen.dart';
import '../../features/authentication/presentation/login_screen.dart';
import '../../features/authentication/presentation/splash_screen.dart';
import '../../features/authentication/presentation/student_registration_screen.dart';
import '../../features/authentication/presentation/teacher_pending_screen.dart';
import '../../features/authentication/presentation/teacher_registration_screen.dart';
import '../../features/authentication/presentation/verification_status_screen.dart';
import '../../features/dashboard/presentation/student_home_screen.dart';
import '../../features/messages/presentation/messages_screen.dart';
import '../../features/notices/presentation/notices_screen.dart';
import '../../features/notifications/presentation/notification_preferences_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/profile/presentation/digital_id_card_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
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

class _RouterRefreshListenable extends ChangeNotifier {
  void trigger() => notifyListeners();
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshListenable();
  ref.onDispose(refreshListenable.dispose);

  ref.listen<AuthState>(authControllerProvider, (prev, next) {
    refreshListenable.trigger();
  });

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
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
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const StudentRegistrationScreen(),
      ),
      GoRoute(
        path: '/register-teacher',
        builder: (context, state) => const TeacherRegistrationScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotResetPasswordScreen(),
      ),
      GoRoute(
        path: '/verification-status',
        builder: (context, state) => const VerificationStatusScreen(),
      ),
      GoRoute(
        path: '/teacher-pending',
        builder: (context, state) => const TeacherPendingScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          final l10n = AppLocalizations.of(context)!;
          return RoleShellScaffold(
            navigationShell: navigationShell,
            destinations: [
              RoleDestination(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
                label: l10n.homeTabLabel,
              ),
              RoleDestination(
                icon: Icons.calendar_today_outlined,
                selectedIcon: Icons.calendar_today,
                label: l10n.routineTabLabel,
              ),
              RoleDestination(
                icon: Icons.menu_book_outlined,
                selectedIcon: Icons.menu_book,
                label: l10n.materialsTabLabel,
              ),
              RoleDestination(
                icon: Icons.campaign_outlined,
                selectedIcon: Icons.campaign,
                label: l10n.noticesTabLabel,
              ),
              RoleDestination(
                icon: Icons.person_outline,
                selectedIcon: Icons.person,
                label: l10n.profileTabLabel,
              ),
            ],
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
                    path: 'attendance',
                    builder: (context, state) =>
                        const StudentAttendanceScreen(),
                  ),
                  GoRoute(
                    path: 'assignments',
                    builder: (context, state) =>
                        const StudentAssignmentsScreen(),
                  ),
                  GoRoute(
                    path: 'results',
                    builder: (context, state) => const StudentResultsScreen(),
                  ),
                  GoRoute(
                    path: 'exams',
                    builder: (context, state) =>
                        const StudentExamScheduleScreen(),
                  ),
                  GoRoute(
                    path: 'teachers',
                    builder: (context, state) => const TeacherDirectoryScreen(),
                  ),
                  GoRoute(
                    path: 'messages',
                    builder: (context, state) => const MessagesScreen(),
                  ),
                  GoRoute(
                    path: 'security',
                    builder: (context, state) => const AccountSecurityScreen(),
                  ),
                  GoRoute(
                    path: 'id-card',
                    builder: (context, state) => const DigitalIdCardScreen(),
                  ),
                  GoRoute(
                    path: 'notifications',
                    builder: (context, state) =>
                        const NotificationsScreen(isTeacher: false),
                    routes: [
                      GoRoute(
                        path: 'preferences',
                        builder: (context, state) =>
                            const NotificationPreferencesScreen(),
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
                path: '/student/routine',
                builder: (context, state) =>
                    const RoutineScreen(isTeacher: false),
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
                path: '/student/profile',
                builder: (context, state) =>
                    const ProfileScreen(isTeacher: false),
              ),
            ],
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          final l10n = AppLocalizations.of(context)!;
          return RoleShellScaffold(
            navigationShell: navigationShell,
            destinations: [
              RoleDestination(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
                label: l10n.homeTabLabel,
              ),
              RoleDestination(
                icon: Icons.class_outlined,
                selectedIcon: Icons.class_,
                label: l10n.classesTabLabel,
              ),
              RoleDestination(
                icon: Icons.calendar_today_outlined,
                selectedIcon: Icons.calendar_today,
                label: l10n.routineTabLabel,
              ),
              RoleDestination(
                icon: Icons.campaign_outlined,
                selectedIcon: Icons.campaign,
                label: l10n.noticesTabLabel,
              ),
              RoleDestination(
                icon: Icons.person_outline,
                selectedIcon: Icons.person,
                label: l10n.profileTabLabel,
              ),
            ],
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
                    builder: (context, state) => const TeacherExamsScreen(),
                  ),
                  GoRoute(
                    path: 'materials',
                    builder: (context, state) => const TeacherMaterialsScreen(),
                  ),
                  GoRoute(
                    path: 'assignments',
                    builder: (context, state) =>
                        const TeacherAssignmentsScreen(),
                  ),
                  GoRoute(
                    path: 'guide-students',
                    builder: (context, state) => const GuideStudentsScreen(),
                  ),
                  GoRoute(
                    path: 'messages',
                    builder: (context, state) => const MessagesScreen(),
                  ),
                  GoRoute(
                    path: 'security',
                    builder: (context, state) => const AccountSecurityScreen(),
                  ),
                  GoRoute(
                    path: 'id-card',
                    builder: (context, state) => const DigitalIdCardScreen(),
                  ),
                  GoRoute(
                    path: 'notifications',
                    builder: (context, state) =>
                        const NotificationsScreen(isTeacher: true),
                    routes: [
                      GoRoute(
                        path: 'preferences',
                        builder: (context, state) =>
                            const NotificationPreferencesScreen(),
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
                path: '/teacher/routine',
                builder: (context, state) =>
                    const RoutineScreen(isTeacher: true),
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
    ],
  );
});
