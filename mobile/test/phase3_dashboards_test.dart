import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/app.dart';
import 'package:saic_campus/app/router/app_router.dart';
import 'package:saic_campus/app/theme/theme_controller.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/core/widgets/role_shell_scaffold.dart';
import 'package:saic_campus/core/widgets/saic_app_bar.dart';
import 'package:saic_campus/core/widgets/saic_cards.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/dashboard/presentation/student_home_screen.dart';
import 'package:saic_campus/features/profile/presentation/profile_screen.dart';
import 'package:saic_campus/features/profile/presentation/student_profile_drawer.dart';

class _Phase3TestAuthRepository implements AuthRepository {
  _Phase3TestAuthRepository({
    required this.isTeacher,
    this.teacherPermissions = const <String>['routine.read', 'attendance.read'],
    this.failOverviewOnce = false,
  });

  final bool isTeacher;
  final List<String> teacherPermissions;
  bool failOverviewOnce;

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

Future<ProviderContainer> _bootAndLogin(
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

  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(memoryDb),
      secureTokenStorageProvider.overrideWithValue(_TestSecureTokenStorage()),
      authRepositoryProvider.overrideWithValue(repo),
      academicModulesRepositoryProvider.overrideWithValue(modulesRepository),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const SaicCampusApp(),
    ),
  );
  final loginFields = find.byType(TextField);
  for (var frame = 0; frame < 40 && loginFields.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(loginFields, findsWidgets);

  final fields = find.byType(TextField);
  await tester.enterText(fields.at(0), 'user@saic.edu.example');
  await tester.enterText(fields.at(1), 'Password123!');
  await tester.tap(find.byType(FilledButton));
  await tester.pumpAndSettle();

  return container;
}

void main() {
  for (final scenario in [
    (width: 390.0, scale: 1.0, singleColumn: false),
    (width: 1100.0, scale: 1.0, singleColumn: false),
    (width: 360.0, scale: 2.0, singleColumn: true),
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
        final tiles = find.byType(SaicQuickActionTile);
        expect(tiles, findsNWidgets(6));
        final first = tester.getTopLeft(tiles.at(0));
        final second = tester.getTopLeft(tiles.at(1));
        if (scenario.singleColumn) {
          expect(second.dx, closeTo(first.dx, 1));
          expect(second.dy, greaterThan(first.dy));
        } else {
          expect(second.dx, greaterThan(first.dx));
          expect(second.dy, closeTo(first.dy, 1));
          if (scenario.width >= 1000) {
            final third = tester.getTopLeft(tiles.at(2));
            expect(third.dx, greaterThan(second.dx));
            expect(third.dy, closeTo(first.dy, 1));
          }
        }
        final labels = find.descendant(of: tiles, matching: find.byType(Text));
        expect(labels, findsWidgets);
        for (final label in tester.widgetList<Text>(labels)) {
          expect(label.maxLines, isNull);
        }
      },
    );
  }

  testWidgets(
    'Student shell supports 4 tabs, profile drawer, data, Bangla l10n, and dark theme',
    (tester) async {
      final container = await _bootAndLogin(
        tester,
        _Phase3TestAuthRepository(isTeacher: false, failOverviewOnce: true),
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

      final dockRect = tester.getRect(find.byType(SaicFloatingLiquidNavBar));
      expect(dockRect.width, lessThan(tester.view.physicalSize.width));
      expect(dockRect.bottom, closeTo(tester.view.physicalSize.height - 4, 1));

      tester.view.viewPadding = const FakeViewPadding(bottom: 24);
      tester.view.padding = const FakeViewPadding(bottom: 24);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byType(SaicFloatingLiquidNavBar)).bottom,
        closeTo(tester.view.physicalSize.height - 24, 1),
      );
      tester.view.viewPadding = FakeViewPadding.zero;
      tester.view.padding = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      // Error state appears cleanly and Retry recovers real academic data
      expect(find.text('Temporary network error'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Diploma in Engineering'), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(SaicScrollMotion.progress.value, greaterThan(0));
      final vectorPaint = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter is SaicHeaderVectorPainter,
        ),
      );
      expect(
        (vectorPaint.painter! as SaicHeaderVectorPainter).progress,
        SaicScrollMotion.progress.value,
      );
      await tester.scrollUntilVisible(
        find.text('17/20'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('85%'), findsOneWidget);
      expect(SaicScrollMotion.progress.value, greaterThan(0));
      expect(
        find.byWidgetPredicate(
          (widget) => widget is LinearProgressIndicator && widget.value == 0.85,
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.textContaining('CST-101 — Computer Fundamentals'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('CST-101 — Computer Fundamentals'),
        findsOneWidget,
      );

      final activeTabScroll = tester.state<ScrollableState>(
        find.byType(Scrollable).last,
      );
      expect(activeTabScroll.position.pixels, greaterThan(0));
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Home'),
        ),
      );
      await tester.pumpAndSettle();
      expect(activeTabScroll.position.pixels, closeTo(0, 1));

      // Student navigation keeps exactly the four primary destinations.
      expect(find.byType(SaicFloatingLiquidNavBar), findsOneWidget);
      expect(
        tester
            .widget<SaicFloatingLiquidNavBar>(
              find.byType(SaicFloatingLiquidNavBar),
            )
            .destinations,
        hasLength(4),
      );
      expect(find.text('Routine'), findsWidgets);
      expect(find.text('Materials'), findsWidgets);
      expect(find.text('Notices'), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Profile'),
        ),
        findsNothing,
      );

      // Cross-role route guard prevents verified student from navigating to /teacher
      container.read(appRouterProvider).go('/teacher');
      await tester.pumpAndSettle();
      expect(find.byType(StudentHomeScreen), findsOneWidget);
      expect(find.text('Student Portal'), findsNothing);
      expect(find.text('Learn • Manage • Grow'), findsNothing);

      // Navigate to Routine tab -> shows empty Phase 4 notice & enrolled subject
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Routine'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No Routine Published Yet'), findsOneWidget);

      // Navigate to Study Materials tab -> shows subject chip & Phase 5 empty state
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Materials'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No Study Materials Yet'), findsWidgets);
      expect(find.text('CST-101'), findsOneWidget);

      // Navigate to Notices tab
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Notices'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No Notices Published'), findsOneWidget);

      // Profile is opened from the dashboard avatar drawer, not a tab.
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Home'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SaicFloatingLiquidNavBar>(
              find.byType(SaicFloatingLiquidNavBar),
            )
            .selectedIndex,
        0,
      );
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(StudentProfileDrawer), findsOneWidget);
      expect(find.text('Amina Rahman'), findsWidgets);
      final drawerScroll = find.descendant(
        of: find.byType(StudentProfileDrawer),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Digital ID card'),
        160,
        scrollable: drawerScroll.first,
      );
      expect(find.text('Digital ID card'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Profile'),
        -160,
        scrollable: drawerScroll.first,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(StudentProfileDrawer),
          matching: find.text('Profile'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Diploma in Engineering'), findsOneWidget);
      expect(
        find.textContaining('College ID documents remain strictly private'),
        findsOneWidget,
      );

      final profileScrollable = find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(Scrollable),
      );
      await tester.drag(profileScrollable, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('বাংলা'));
      await tester.pumpAndSettle();
      expect(find.text('অ্যাকাউন্ট সেটিংস'), findsOneWidget);

      await tester.drag(profileScrollable, const Offset(0, -150));
      await tester.pumpAndSettle();
      container
          .read(themeControllerProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(container.read(themeControllerProvider), ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.byType(ProfileScreen))).brightness,
        Brightness.dark,
      );
    },
  );

  testWidgets(
    'Teacher shell routes to 4 tabs, enforces student route guard, and shows class roster',
    (tester) async {
      final container = await _bootAndLogin(
        tester,
        _Phase3TestAuthRepository(isTeacher: true),
      );

      expect(find.text('Teacher Portal'), findsOneWidget);
      expect(find.text('Assigned Sections'), findsOneWidget);
      expect(find.text('Assigned Subjects'), findsOneWidget);

      // Cross-role route guard prevents verified teacher from navigating to /student
      container.read(appRouterProvider).go('/student');
      await tester.pumpAndSettle();
      expect(find.text('Teacher Portal'), findsOneWidget);

      // Navigate to My Classes tab and inspect assigned class roster
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('My Classes'),
        ),
      );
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

      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('My Classes'),
        ),
      );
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
