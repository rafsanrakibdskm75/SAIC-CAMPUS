import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/app.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/dashboard/presentation/student_home_screen.dart';

class _MockAuthRepository implements AuthRepository {
  _MockAuthRepository({required this.scenario});

  final String scenario;
  int resubmitCalls = 0;

  @override
  Future<UserSummaryDto?> restoreSession() async => null;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    switch (scenario) {
      case 'pending_student':
        return const UserSummaryDto(
          id: 'stu-1',
          email: 'pending@saic.edu.example',
          fullName: 'Pending Student',
          accountStatus: 'PENDING_VERIFICATION',
          roles: <String>['STUDENT'],
          permissions: <String>[],
        );
      case 'rejected_student':
        return UserSummaryDto(
          id: 'stu-2',
          email: 'rejected@saic.edu.example',
          fullName: 'Rejected Student',
          accountStatus: resubmitCalls > 0
              ? 'PENDING_VERIFICATION'
              : 'REJECTED',
          roles: const <String>['STUDENT'],
          permissions: const <String>[],
        );
      case 'verified_student':
        return const UserSummaryDto(
          id: 'stu-3',
          email: 'verified@saic.edu.example',
          fullName: 'Verified Student User',
          accountStatus: 'VERIFIED',
          roles: <String>['STUDENT'],
          permissions: <String>['student.profile.read'],
        );
      case 'teacher':
        return const UserSummaryDto(
          id: 'tea-1',
          email: 'teacher@saic.edu.example',
          fullName: 'Faculty Teacher',
          accountStatus: 'VERIFIED',
          roles: <String>['TEACHER'],
          permissions: <String>['attendance.manage'],
        );
      case 'incomplete_teacher':
        // Simulates a teacher who was invited but has not yet accepted the
        // invitation (accountStatus = INCOMPLETE). Backend blocks login for
        // INCOMPLETE accounts, so this scenario is only reachable if future
        // code issues tokens for incomplete accounts. The router must NOT
        // send this user to the student-only /verification-status screen.
        return const UserSummaryDto(
          id: 'tea-2',
          email: 'invited@saic.edu.example',
          fullName: 'Invited Teacher',
          accountStatus: 'INCOMPLETE',
          roles: <String>['TEACHER'],
          permissions: <String>[],
        );
      default:
        throw const AuthFailure('Invalid email or password');
    }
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
    if (scenario == 'rejected_student' && resubmitCalls == 0) {
      return const VerificationStatusDto(
        accountStatus: 'REJECTED',
        studentIdNumber: 'SAIC-99',
        latestStatus: 'REJECTED',
        attemptNumber: 1,
        rejectionReason: 'College ID card photo was cropped',
      );
    }
    return const VerificationStatusDto(
      accountStatus: 'PENDING_VERIFICATION',
      studentIdNumber: 'SAIC-99',
      latestStatus: 'PENDING_VERIFICATION',
      attemptNumber: 1,
    );
  }

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) async {
    resubmitCalls += 1;
    return const VerificationStatusDto(
      accountStatus: 'PENDING_VERIFICATION',
      studentIdNumber: 'SAIC-99-NEW',
      latestStatus: 'PENDING_VERIFICATION',
      attemptNumber: 2,
    );
  }

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async {
    return const StudentAcademicOverviewDto(
      studentIdNumber: 'SAIC-2026-001',
      programName: 'Diploma in Engineering',
      departmentName: 'Computer Science & Technology',
      sessionName: '2025-26',
      termName: '1st Semester',
      batchName: 'CST-25',
      sectionName: 'Section A',
    );
  }

  @override
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments() async {
    return const TeacherAssignmentsResponseDto(
      designation: 'Lecturer',
      departmentName: 'Computer Science & Technology',
      assignments: <TeacherAssignmentItemDto>[
        TeacherAssignmentItemDto(
          id: 'as-1',
          sectionId: 'sec-1',
          sectionName: 'Section A',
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
  ) async => const [];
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
      const StudentAttendanceSummaryDto(
        totalSessions: 0,
        attendedSessions: 0,
        percentage: 0,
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

Future<void> _signInWithScenario(
  WidgetTester tester,
  _MockAuthRepository repo,
) async {
  final memoryDb = AppDatabase(NativeDatabase.memory());
  addTearDown(memoryDb.close);

  await tester.pumpWidget(
    SaicAppScope(
      database: memoryDb,
      authRepository: repo,
      tokenStorage: _TestSecureTokenStorage(),
      academicModulesRepository: _EmptyAcademicModulesRepository(),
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
}

void main() {
  testWidgets(
    'Pending student is blocked from Student Portal and routed to Verification Pending',
    (tester) async {
      await _signInWithScenario(
        tester,
        _MockAuthRepository(scenario: 'pending_student'),
      );
      expect(find.text('Verification Pending'), findsOneWidget);
      expect(find.byType(StudentHomeScreen), findsNothing);
    },
  );

  testWidgets(
    'Rejected student sees rejection reason and can trigger resubmission',
    (tester) async {
      final repo = _MockAuthRepository(scenario: 'rejected_student');
      await _signInWithScenario(tester, repo);

      expect(find.text('Verification Rejected'), findsOneWidget);
      expect(
        find.textContaining('College ID card photo was cropped'),
        findsOneWidget,
      );

      await tester.tap(find.text('Resubmit Verification'));
      await tester.pumpAndSettle();

      expect(repo.resubmitCalls, 1);
      expect(find.text('Verification Pending'), findsOneWidget);
    },
  );

  testWidgets(
    'Verified student lands on Student Portal with verified academic details',
    (tester) async {
      await _signInWithScenario(
        tester,
        _MockAuthRepository(scenario: 'verified_student'),
      );

      expect(find.byType(StudentHomeScreen), findsOneWidget);
      expect(find.text('Student Portal'), findsNothing);
      expect(find.text('Verified Student'), findsOneWidget);
      expect(find.textContaining('SAIC-2026-001'), findsOneWidget);
      expect(
        find.textContaining('Computer Science & Technology'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Teacher role routes to Teacher Portal showing assigned classes',
    (tester) async {
      await _signInWithScenario(
        tester,
        _MockAuthRepository(scenario: 'teacher'),
      );

      expect(find.text('My Classes'), findsWidgets);
      expect(find.text("Today's Teaching Schedule"), findsOneWidget);
      expect(find.text('Faculty Teacher'), findsOneWidget);
    },
  );

  // Regression test for R-1: an INCOMPLETE (pre-invite-acceptance) teacher
  // must be routed to /teacher-pending, NOT to /verification-status which
  // calls GET /verification/status and returns 404 for teacher accounts.
  testWidgets(
    'Incomplete teacher is routed to Teacher Account Setup Pending, not verification screen',
    (tester) async {
      await _signInWithScenario(
        tester,
        _MockAuthRepository(scenario: 'incomplete_teacher'),
      );

      // Must see the teacher-specific pending screen.
      expect(find.text('Account Setup Pending'), findsOneWidget);
      // Must NOT be on the student verification screen.
      expect(find.text('Verification Pending'), findsNothing);
      expect(find.text('Resubmit Verification'), findsNothing);
    },
  );
}
