import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/app.dart';
import 'package:saic_campus/app/theme/theme_cubit.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/localization/locale_cubit.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/dashboard/presentation/student_home_screen.dart';

class _RedesignAuthRepository implements AuthRepository {
  _RedesignAuthRepository({this.avatarUrl});

  final String? avatarUrl;

  UserSummaryDto get _user => UserSummaryDto(
    id: 'student-redesign-1',
    email: 'sakib@saic.edu.bd',
    fullName: 'Md. Sakib Hasan',
    accountStatus: 'VERIFIED',
    roles: const <String>['STUDENT'],
    permissions: const <String>['routine.read'],
    studentIdNumber: 'SIMT-2025-002',
    avatarUrl: avatarUrl,
    departmentName: 'Computer Science & Technology',
  );

  @override
  Future<UserSummaryDto?> restoreSession() async => _user;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) async => _user;

  @override
  Future<void> logout() async {}

  @override
  Future<AcademicCatalogDto> fetchAcademicCatalog() async =>
      const AcademicCatalogDto(
        programs: <AcademicNodeDto>[],
        departments: <AcademicNodeDto>[],
        sessions: <AcademicNodeDto>[],
        terms: <AcademicNodeDto>[],
        batches: <AcademicNodeDto>[],
        sections: <AcademicNodeDto>[],
      );

  @override
  Future<void> registerStudent(StudentRegistrationInput input) async {}

  @override
  Future<VerificationStatusDto> fetchVerificationStatus() async =>
      const VerificationStatusDto(accountStatus: 'VERIFIED');

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) async => const VerificationStatusDto(accountStatus: 'VERIFIED');

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async =>
      const StudentAcademicOverviewDto(
        studentIdNumber: 'SIMT-2025-002',
        verifiedStudentIdNumber: 'SIMT-2025-002',
        programName: 'Diploma in Engineering',
        departmentName: 'Computer Science & Technology',
        sessionName: '2025-26',
        termName: 'Semester 2',
        batchName: 'CST-25',
        sectionName: 'A',
        subjectOfferings: <StudentSubjectOfferingDto>[
          StudentSubjectOfferingDto(
            id: 'off-1',
            subjectCode: 'CST-101',
            subjectName: 'Computer Fundamentals',
            creditHours: 3,
          ),
        ],
      );

  @override
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments() async =>
      const TeacherAssignmentsResponseDto(
        designation: '',
        departmentName: '',
        assignments: <TeacherAssignmentItemDto>[],
      );

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherClassRoster(
    String sectionId,
  ) async => const <Map<String, dynamic>>[];
}

class _TestSecureTokenStorage extends SecureTokenStorage {
  @override
  Future<String?> readAccessToken() async => 'test-token';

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

class _RedesignModulesRepository implements AcademicModulesRepository {
  const _RedesignModulesRepository();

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
      const <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> fetchMaterialDownload(String materialId) async =>
      const <String, dynamic>{'url': 'http://localhost/download'};

  @override
  Future<List<StudentAssignmentDto>> fetchStudentAssignments() async =>
      const <StudentAssignmentDto>[];

  @override
  Future<StudentAttendanceSummaryDto> fetchStudentAttendance() async =>
      const StudentAttendanceSummaryDto(
        totalSessions: 10,
        attendedSessions: 9,
        percentage: 90,
        subjects: <StudentSubjectAttendanceDto>[],
        recentRecords: <Map<String, dynamic>>[],
      );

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
      CachedResourceResult<StudentAttendanceSummaryDto>(
        data: await fetchStudentAttendance(),
      );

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
  ) async => const <String, dynamic>{'downloadUrl': '/api/v1/storage/download'};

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

Future<void> _pumpStudentApp(
  WidgetTester tester, {
  String? avatarUrl,
  Size viewportSize = const Size(390, 844),
  double textScale = 1.0,
  bool dark = false,
  bool bangla = false,
  bool disableAnimations = false,
}) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = viewportSize;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);

  final themeCubit = ThemeCubit(
    initialMode: dark ? ThemeMode.dark : ThemeMode.light,
    hydrate: false,
  );
  addTearDown(themeCubit.close);
  final localeCubit = LocaleCubit(
    initialLocale: bangla ? const Locale('bn') : const Locale('en'),
    hydrate: false,
  );
  addTearDown(localeCubit.close);

  await tester.pumpWidget(
    SaicAppScope(
      authRepository: _RedesignAuthRepository(avatarUrl: avatarUrl),
      academicModulesRepository: const _RedesignModulesRepository(),
      database: db,
      tokenStorage: _TestSecureTokenStorage(),
      themeCubit: themeCubit,
      localeCubit: localeCubit,
      hydratePreferences: false,
      autoCheckAppGate: false,
      child: MediaQuery(
        data: MediaQueryData(
          size: viewportSize,
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: const SaicCampusApp(),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 1600));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Student Home renders redesigned sky hero, quick grid, latest notice, and overview cards',
    (tester) async {
      await _pumpStudentApp(tester);

      expect(find.byType(StudentHomeScreen), findsOneWidget);
      expect(find.text('Student Portal'), findsNothing);
      expect(find.text('Learn • Manage • Grow'), findsNothing);
      expect(find.textContaining(',,'), findsNothing);
      expect(find.byTooltip('Notifications'), findsOneWidget);

      expect(find.text('Md. Sakib Hasan'), findsWidgets);
      expect(find.textContaining('SIMT-2025-002'), findsOneWidget);
      expect(find.text('My Courses'), findsOneWidget);
      expect(find.text('Class Schedule'), findsOneWidget);
      expect(find.text('Exam Info'), findsOneWidget);
      expect(find.text('Results'), findsOneWidget);
      expect(find.text('Payments'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.text('Latest Notice'), findsOneWidget);
      expect(find.text('Academic Overview'), findsOneWidget);
    },
  );

  testWidgets(
    'Student floating pill dock switches across Home, Academics, Notices, and Settings',
    (tester) async {
      await _pumpStudentApp(tester);

      for (final tab in <String>['Home', 'Academics', 'Notices', 'Settings']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'Floating pill dock extends body and syncs with router',
    (tester) async {
      await _pumpStudentApp(tester);

      final shellScaffold = tester.widget<Scaffold>(
        find
            .ancestor(
              of: find.byTooltip('Routine'),
              matching: find.byType(Scaffold),
            )
            .first,
      );
      expect(shellScaffold.extendBody, isTrue);

      await tester.tap(find.text('Notices').last);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.text('Academics').last);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go('/student/materials');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Dark theme, Bangla locale, reduced motion, and 200% text scale render cleanly on 360dp phone',
    (tester) async {
      await _pumpStudentApp(
        tester,
        viewportSize: const Size(360, 800),
        textScale: 2.0,
        dark: true,
        bangla: true,
        disableAnimations: true,
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(StudentHomeScreen), findsOneWidget);
      expect(find.byTooltip('রুটিন'), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(StudentHomeScreen))).brightness,
        Brightness.dark,
      );
    },
  );
}
