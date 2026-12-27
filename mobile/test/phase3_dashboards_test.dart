import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/app.dart';
import 'package:saic_campus/app/theme/theme_cubit.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/core/widgets/role_shell_scaffold.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/dashboard/presentation/student_home_screen.dart';
import 'package:saic_campus/features/profile/presentation/profile_screen.dart';

class _Phase3TestAuthRepository implements AuthRepository {
  _Phase3TestAuthRepository({
    required this.isTeacher,
    this.teacherPermissions = const <String>['routine.read', 'attendance.read'],
  });

  final bool isTeacher;
  final List<String> teacherPermissions;
  bool failOverviewOnce = false;

  @override
  Future<UserSummaryDto?> restoreSession() async => null;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    if (isTeacher) {
      return UserSummaryDto(
        id: 'teacher-1',
        email: 'teacher@saic.edu.example',
        fullName: 'Farhana Karim',
        accountStatus: 'VERIFIED',
        roles: const <String>['TEACHER'],
        permissions: teacherPermissions,
      );
    }
    return const UserSummaryDto(
      id: 'student-1',
      email: 'student@saic.edu.example',
      fullName: 'Amina Rahman',
      accountStatus: 'VERIFIED',
      roles: <String>['STUDENT'],
      permissions: <String>['student.profile.read', 'routine.read'],
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AcademicCatalogDto> fetchAcademicCatalog() async {
    return const AcademicCatalogDto(
      programs: <AcademicNodeDto>[],
      departments: <AcademicNodeDto>[],
      sessions: <AcademicNodeDto>[],
      terms: <AcademicNodeDto>[],
      batches: <AcademicNodeDto>[],
      sections: <AcademicNodeDto>[],
    );
  }

  @override
  Future<void> registerStudent(StudentRegistrationInput input) async {}

  @override
  Future<VerificationStatusDto> fetchVerificationStatus() async {
    return const VerificationStatusDto(accountStatus: 'VERIFIED');
  }

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) async {
    return const VerificationStatusDto(accountStatus: 'PENDING_VERIFICATION');
  }

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async {
    if (failOverviewOnce) {
      failOverviewOnce = false;
      throw const AuthFailure('Temporary network error');
    }
    return const StudentAcademicOverviewDto(
      studentIdNumber: 'SAIC-CST-2501',
      verifiedStudentIdNumber: 'SAIC-CST-2501',
      programName: 'Diploma in Engineering',
      departmentName: 'Computer Science & Technology',
      sessionName: '2025-26',
      termName: '1st Semester',
      batchName: 'CST-25',
      sectionName: 'Section A',
      subjectOfferings: <StudentSubjectOfferingDto>[
        StudentSubjectOfferingDto(
          id: 'off-1',
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          creditHours: 3,
        ),
      ],
    );
  }

  @override
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments() async {
    return const TeacherAssignmentsResponseDto(
      designation: 'Lecturer',
      departmentName: 'Computer Science & Technology',
      assignments: <TeacherAssignmentItemDto>[
        TeacherAssignmentItemDto(
          id: 'assign-1',
          sectionId: 'sec-1',
          sectionName: 'Section A',
          batchName: 'CST-25',
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          termName: '1st Semester',
        ),
      ],
    );
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherClassRoster(
    String sectionId,
  ) async {
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'enrollmentId': 'enr-1',
        'studentProfileId': 'prof-1',
        'studentIdNumber': 'SAIC-CST-2501',
        'fullName': 'Amina Rahman',
      },
    ];
  }
}

class _TestSecureTokenStorage extends SecureTokenStorage {
  @override
  Future<String?> readAccessToken() async => null;

  @override
  Future<String?> readCachedUserJson() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> saveCachedUserJson(String userJson) async {}
}

class _EmptyAcademicModulesRepository implements AcademicModulesRepository {
  const _EmptyAcademicModulesRepository({
    this.attendanceSummary = const StudentAttendanceSummaryDto(
      totalSessions: 0,
      attendedSessions: 0,
      percentage: 0,
      subjects: <StudentSubjectAttendanceDto>[],
      recentRecords: <Map<String, dynamic>>[],
    ),
  });

  final StudentAttendanceSummaryDto attendanceSummary;

  @override
  Future<List<StudyMaterialDto>> fetchTeacherMaterials({
    String? subjectOfferingId,
  }) async => const <StudyMaterialDto>[];

  @override
  Future<void> uploadTeacherMaterial({
    required String subjectOfferingId,
    required String title,
    String? description,
    required String status,
    required Uint8List fileBytes,
    required String filename,
    void Function(int sent, int total)? onSendProgress,
  }) async {}

  @override
  Future<void> updateTeacherMaterialStatus({
    required String materialId,
    required String status,
  }) async {}

  @override
  Future<Map<String, dynamic>> fetchExamDetail(String examId) async =>
      <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> fetchMaterialDownload(String materialId) async =>
      <String, dynamic>{'url': 'http://localhost/download'};

  @override
  Future<List<StudentAssignmentDto>> fetchStudentAssignments() async =>
      const <StudentAssignmentDto>[];

  @override
  Future<StudentAttendanceSummaryDto> fetchStudentAttendance() async =>
      attendanceSummary;

  @override
  Future<List<StudyMaterialDto>> fetchStudentMaterials({
    String? subjectOfferingId,
  }) async => const <StudyMaterialDto>[];

  @override
  Future<List<NoticeDto>> fetchStudentNotices() async => const <NoticeDto>[];

  @override
  Future<List<StudentExamResultDto>> fetchStudentResults() async =>
      const <StudentExamResultDto>[];

  @override
  Future<List<RoutineEntryDto>> fetchStudentRoutine() async =>
      const <RoutineEntryDto>[];

  @override
  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  ) async => const CachedResourceResult<List<RoutineEntryDto>>(
    data: <RoutineEntryDto>[],
  );

  @override
  Future<CachedResourceResult<StudentAttendanceSummaryDto>>
  fetchStudentAttendanceCached(String userId) async =>
      CachedResourceResult(data: await fetchStudentAttendance());

  @override
  Future<CachedResourceResult<List<NoticeDto>>> fetchStudentNoticesCached(
    String userId,
  ) async => const CachedResourceResult<List<NoticeDto>>(data: <NoticeDto>[]);

  @override
  Future<Map<String, dynamic>> fetchNoticeDownload(String noticeId) async =>
      const <String, dynamic>{};

  @override
  Future<void> reviewTeacherSubmission({
    required String submissionId,
    required String status,
    String? feedback,
  }) async {}

  @override
  Future<List<StudentExamScheduleDto>> fetchStudentExams() async =>
      const <StudentExamScheduleDto>[];

  @override
  Future<List<TeacherDirectoryItemDto>> fetchStudentTeachers({
    String? departmentId,
    String? search,
  }) async => const <TeacherDirectoryItemDto>[];

  @override
  Future<void> updateMyPhone(String phone) async {}

  @override
  Future<void> changeMyPassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherAssignments() async =>
      const <Map<String, dynamic>>[];

  @override
  Future<void> createTeacherAssignment({
    required String subjectOfferingId,
    required String title,
    required String instructions,
    required String dueAtUtc,
    required num maxMarks,
    String status = 'PUBLISHED',
    Uint8List? fileBytes,
    String? filename,
    void Function(int sent, int total)? onSendProgress,
  }) async {}

  @override
  Future<void> publishTeacherAssignment(String assignmentId) async {}

  @override
  Future<void> archiveTeacherAssignment(String assignmentId) async {}

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherAssignmentSubmissions(
    String assignmentId,
  ) async => const <Map<String, dynamic>>[];

  @override
  Future<void> gradeTeacherSubmission({
    required String submissionId,
    required num marksAwarded,
    String? feedback,
  }) async {}

  @override
  Future<Map<String, dynamic>> fetchSubmissionDownload(
    String submissionId,
  ) async => <String, dynamic>{'downloadUrl': '/api/v1/storage/download'};

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherExams() async =>
      const <Map<String, dynamic>>[];

  @override
  Future<List<NoticeDto>> fetchTeacherNotices() async => const <NoticeDto>[];

  @override
  Future<List<RoutineEntryDto>> fetchTeacherRoutine() async =>
      const <RoutineEntryDto>[];

  @override
  Future<void> submitExamMarks({
    required String examId,
    required List<Map<String, dynamic>> marks,
  }) async {}

  @override
  Future<void> submitStudentAssignment({
    required String assignmentId,
    String? textContent,
    Uint8List? fileBytes,
    String? filename,
    void Function(int sent, int total)? onSendProgress,
  }) async {}

  @override
  Future<void> submitTeacherAttendance({
    required String subjectOfferingId,
    required String sessionDate,
    required List<Map<String, dynamic>> records,
    String? notes,
  }) async {}
}

typedef _Phase3Handle = ({ThemeCubit themeCubit});

Future<_Phase3Handle> _bootAndLogin(
  WidgetTester tester,
  _Phase3TestAuthRepository repo, {
  Size viewportSize = const Size(390, 844),
  AcademicModulesRepository modulesRepository =
      const _EmptyAcademicModulesRepository(),
}) async {
  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final memoryDb = AppDatabase(NativeDatabase.memory());
  addTearDown(memoryDb.close);

  final themeCubit = ThemeCubit(hydrate: false);
  addTearDown(themeCubit.close);

  await tester.pumpWidget(
    SaicAppScope(
      database: memoryDb,
      tokenStorage: _TestSecureTokenStorage(),
      authRepository: repo,
      academicModulesRepository: modulesRepository,
      themeCubit: themeCubit,
      hydratePreferences: false,
      autoCheckAppGate: false,
      child: const SaicCampusApp(),
    ),
  );
  final emailPill = find.text('Sign in with Email / ID');
  for (var frame = 0; frame < 40 && emailPill.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(emailPill, findsOneWidget);
  await tester.tap(emailPill);
  await tester.pumpAndSettle();

  final fields = find.byType(TextField);
  expect(fields, findsWidgets);
  await tester.enterText(fields.at(0), 'user@saic.edu.example');
  await tester.enterText(fields.at(1), 'Password123!');
  await tester.tap(find.byType(FilledButton));
  await tester.pumpAndSettle();

  return (themeCubit: themeCubit);
}

void main() {
  for (final scenario in [
    (width: 390.0, scale: 1.0),
    (width: 1100.0, scale: 1.0),
    (width: 360.0, scale: 2.0),
  ]) {
    testWidgets(
      'Student actions adapt at ${scenario.width} with text scale ${scenario.scale}',
      (tester) async {
        await _bootAndLogin(
          tester,
          _Phase3TestAuthRepository(isTeacher: false),
          viewportSize: Size(scenario.width, 844),
        );
        tester.platformDispatcher.textScaleFactorTestValue = scenario.scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpAndSettle();

        for (final label in const [
          'My Courses',
          'Class Schedule',
          'Exam Info',
          'Results',
          'Payments',
          'More',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Student shell supports 4 tabs, profile drawer, data, Bangla l10n, and dark theme',
    (tester) async {
      final handle = await _bootAndLogin(
        tester,
        _Phase3TestAuthRepository(isTeacher: false),
        modulesRepository: const _EmptyAcademicModulesRepository(
          attendanceSummary: StudentAttendanceSummaryDto(
            totalSessions: 20,
            attendedSessions: 17,
            percentage: 85,
            subjects: <StudentSubjectAttendanceDto>[],
            recentRecords: <Map<String, dynamic>>[],
          ),
        ),
      );

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Academics'), findsOneWidget);
      expect(find.text('Notices'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.byTooltip('Routine'), findsOneWidget);

      // Overview academic details load cleanly
      expect(find.textContaining('Diploma in Engineering'), findsOneWidget);
      expect(find.textContaining('85%'), findsOneWidget);
      expect(find.text('My Courses'), findsOneWidget);
      expect(find.text('Latest Notice'), findsOneWidget);

      // Cross-role route guard prevents verified student from navigating to /teacher
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/teacher');
      await tester.pumpAndSettle();
      expect(find.byType(StudentHomeScreen), findsOneWidget);

      // Navigate to Routine via center FAB -> shows empty state
      await tester.tap(find.byTooltip('Routine'));
      await tester.pumpAndSettle();
      expect(find.text('No Routine Published Yet'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Navigate to Academics tab -> shows subject & empty materials state
      await tester.tap(find.text('Academics'));
      await tester.pumpAndSettle();
      expect(find.text('No Study Materials Yet'), findsWidgets);
      expect(find.text('CST-101'), findsOneWidget);

      // Navigate to Notices tab
      await tester.tap(find.text('Notices'));
      await tester.pumpAndSettle();
      expect(find.text('No Notices Published'), findsOneWidget);

      // Navigate to Settings tab -> ProfileScreen -> Academic Info & App Settings
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      await tester.tap(find.text('Academic Info'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Diploma in Engineering'), findsWidgets);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.tap(find.text('App Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('বাংলা'));
      await tester.pumpAndSettle();
      expect(find.text('সেটিংস'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      handle.themeCubit.setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(handle.themeCubit.state, ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.byType(ProfileScreen))).brightness,
        Brightness.dark,
      );
    },
  );

  testWidgets(
    'Teacher shell routes to 4 tabs, enforces student route guard, and shows class roster',
    (tester) async {
      await _bootAndLogin(
        tester,
        _Phase3TestAuthRepository(isTeacher: true),
      );

      expect(find.text('My Classes'), findsWidgets);
      expect(find.text("Today's Teaching Schedule"), findsOneWidget);

      // Cross-role route guard prevents verified teacher from navigating to /student
      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/student');
      await tester.pumpAndSettle();
      expect(find.text("Today's Teaching Schedule"), findsOneWidget);

      // Navigate to My Classes tab and inspect assigned class roster
      await tester.tap(find.text('My Classes').last);
      await tester.pumpAndSettle();
      expect(find.text('My Assigned Classes'), findsOneWidget);

      await tester.tap(find.textContaining('CST-101 — Computer Fundamentals'));
      await tester.pumpAndSettle();

      expect(find.text('Class Roster & Details'), findsOneWidget);
      expect(find.text('Verified Students: 1'), findsOneWidget);
      expect(find.text('Amina Rahman'), findsOneWidget);
      expect(find.text('SAIC-CST-2501'), findsOneWidget);
    },
  );

  testWidgets(
    'Teacher lacking attendance.read sees safe permission notice when opening roster',
    (tester) async {
      await _bootAndLogin(
        tester,
        _Phase3TestAuthRepository(
          isTeacher: true,
          teacherPermissions: const <String>['routine.read'],
        ),
      );

      await tester.tap(find.text('My Classes').last);
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('CST-101 — Computer Fundamentals'));
      await tester.pumpAndSettle();

      expect(find.textContaining('attendance.read'), findsOneWidget);
    },
  );

  testWidgets(
    'RoleShellScaffold adapts to NavigationRail on tablet width (>= 720dp)',
    (tester) async {
      await _bootAndLogin(
        tester,
        _Phase3TestAuthRepository(isTeacher: false),
        viewportSize: const Size(840, 800),
      );

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(SaicFloatingLiquidNavBar), findsNothing);
    },
  );
}
