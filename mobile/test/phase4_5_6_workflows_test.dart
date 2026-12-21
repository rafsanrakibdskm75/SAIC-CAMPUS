import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/app.dart';
import 'package:saic_campus/app/router/app_router.dart';
import 'package:saic_campus/app/theme/theme_controller.dart';
import 'package:saic_campus/core/localization/locale_controller.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/core/widgets/role_shell_scaffold.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/academic_modules/presentation/document_file_picker.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';

class _Phase456AuthRepository implements AuthRepository {
  _Phase456AuthRepository({required this.isTeacher});

  final bool isTeacher;

  @override
  Future<UserSummaryDto?> restoreSession() async => null;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    if (isTeacher) {
      return const UserSummaryDto(
        id: 'teacher-1',
        email: 'teacher@saic.edu.example',
        fullName: 'Farhana Karim',
        accountStatus: 'VERIFIED',
        roles: <String>['TEACHER'],
        permissions: <String>[
          'routine.read',
          'attendance.read',
          'attendance.manage',
          'result.enter',
          'resource.manage',
          'assignment.create',
          'assignment.grade',
        ],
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
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async {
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
          id: 'off-1',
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
        'student_profile_id': 'prof-1',
        'student_id_number': 'SAIC-CST-2501',
        'full_name': 'Amina Rahman',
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

class _Phase456ModulesRepository implements AcademicModulesRepository {
  String? submittedAssignmentId;
  String? submittedAssignmentText;
  String? submittedAttachmentFilename;
  String? submittedAttendanceOfferingId;
  String? submittedExamId;
  List<Map<String, dynamic>>? submittedMarks;
  String? requestedMaterialId;
  String? uploadedMaterialTitle;
  String? updatedMaterialStatus;
  String? createdAssignmentTitle;
  bool failAttendanceOnce = false;
  bool failGradeOnce = false;
  bool failUploadOnce = false;
  String? gradedSubmissionId;
  num? gradedMarks;

  @override
  Future<List<RoutineEntryDto>> fetchStudentRoutine() async =>
      const <RoutineEntryDto>[
        RoutineEntryDto(
          id: 'r-1',
          weekday: 'SUNDAY',
          startTime: '09:00',
          endTime: '10:00',
          room: 'Lab-201',
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          teacherName: 'Farhana Karim',
          sectionName: 'Section A',
        ),
      ];

  @override
  Future<List<RoutineEntryDto>> fetchTeacherRoutine() async =>
      const <RoutineEntryDto>[
        RoutineEntryDto(
          id: 'r-1',
          weekday: 'SUNDAY',
          startTime: '09:00',
          endTime: '10:00',
          room: 'Lab-201',
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          teacherName: 'Farhana Karim',
          sectionName: 'Section A',
        ),
      ];

  @override
  Future<StudentAttendanceSummaryDto> fetchStudentAttendance() async =>
      const StudentAttendanceSummaryDto(
        totalSessions: 10,
        attendedSessions: 9,
        percentage: 90,
        subjects: <StudentSubjectAttendanceDto>[
          StudentSubjectAttendanceDto(
            subjectOfferingId: 'off-1',
            subjectCode: 'CST-101',
            subjectName: 'Computer Fundamentals',
            total: 10,
            present: 8,
            late: 1,
            absent: 1,
            excused: 0,
            percentage: 90,
          ),
        ],
        recentRecords: <Map<String, dynamic>>[],
      );

  @override
  Future<void> submitTeacherAttendance({
    required String subjectOfferingId,
    required String sessionDate,
    required List<Map<String, dynamic>> records,
    String? notes,
  }) async {
    if (failAttendanceOnce) {
      failAttendanceOnce = false;
      throw StateError('Attendance unavailable');
    }
    submittedAttendanceOfferingId = subjectOfferingId;
  }

  @override
  Future<List<NoticeDto>> fetchStudentNotices() async => const <NoticeDto>[
    NoticeDto(
      id: 'n-1',
      title: 'Midterm Schedule Published',
      body: 'Check your exam hall room before 9:00 AM.',
      priority: 'HIGH',
      audienceType: 'INSTITUTION',
      publishedAtUtc: '2026-11-26T06:00:00.000Z',
    ),
  ];

  @override
  Future<List<NoticeDto>> fetchTeacherNotices() async => fetchStudentNotices();

  @override
  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  ) async => CachedResourceResult<List<RoutineEntryDto>>(
    data: await fetchStudentRoutine(),
  );

  @override
  Future<CachedResourceResult<StudentAttendanceSummaryDto>>
  fetchStudentAttendanceCached(String userId) async =>
      CachedResourceResult(data: await fetchStudentAttendance());

  @override
  Future<CachedResourceResult<List<NoticeDto>>> fetchStudentNoticesCached(
    String userId,
  ) async =>
      CachedResourceResult<List<NoticeDto>>(data: await fetchStudentNotices());

  @override
  Future<Map<String, dynamic>> fetchNoticeDownload(String noticeId) async =>
      const <String, dynamic>{
        'downloadUrl': '/api/v1/storage/download?token=signed',
        'filename': 'notice.pdf',
      };

  @override
  Future<void> reviewTeacherSubmission({
    required String submissionId,
    required String status,
    String? feedback,
  }) async {}

  @override
  Future<List<StudentExamScheduleDto>> fetchStudentExams() async =>
      const <StudentExamScheduleDto>[
        StudentExamScheduleDto(
          id: 'ex-1',
          title: 'Final Exam',
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          termName: '1st Semester',
          sectionName: 'Section A',
          examDateUtc: '2026-12-20T04:00:00.000Z',
          venue: 'Main Auditorium',
        ),
      ];

  @override
  Future<List<TeacherDirectoryItemDto>> fetchStudentTeachers({
    String? departmentId,
    String? search,
  }) async => const <TeacherDirectoryItemDto>[
    TeacherDirectoryItemDto(
      id: 't-1',
      fullName: 'Farhana Karim',
      designation: 'Lecturer',
      departmentCode: 'CST',
      departmentName: 'Computer Science & Technology',
      qualification: 'MSc in CSE',
    ),
  ];

  @override
  Future<void> updateMyPhone(String phone) async {}

  @override
  Future<void> changeMyPassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<List<StudyMaterialDto>> fetchStudentMaterials({
    String? subjectOfferingId,
  }) async => const <StudyMaterialDto>[
    StudyMaterialDto(
      id: 'mat-1',
      subjectOfferingId: 'off-1',
      title: 'Week 1 Binary Systems',
      originalFilename: 'week1_binary.pdf',
      mimeType: 'application/pdf',
      sizeBytes: 20480,
      subjectCode: 'CST-101',
      subjectName: 'Computer Fundamentals',
    ),
  ];

  @override
  Future<Map<String, dynamic>> fetchMaterialDownload(String materialId) async {
    requestedMaterialId = materialId;
    return <String, dynamic>{
      'url': 'http://localhost:3000/api/v1/storage/download?token=signed-demo',
      'filename': 'week1_binary.pdf',
    };
  }

  @override
  Future<List<StudentAssignmentDto>> fetchStudentAssignments() async =>
      const <StudentAssignmentDto>[
        StudentAssignmentDto(
          id: 'asg-1',
          title: 'Binary Conversion Lab',
          instructions: 'Convert the 10 numbers and upload notes.',
          dueAtUtc: '2026-12-10T12:00:00.000Z',
          maxMarks: 20,
          allowResubmission: true,
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
        ),
      ];

  @override
  Future<List<StudyMaterialDto>> fetchTeacherMaterials({
    String? subjectOfferingId,
  }) async => const <StudyMaterialDto>[
    StudyMaterialDto(
      id: 'tmat-1',
      subjectOfferingId: 'off-1',
      title: 'Lecture 1 Slides',
      originalFilename: 'lec1.pdf',
      mimeType: 'application/pdf',
      sizeBytes: 10240,
      subjectCode: 'CST-101',
      subjectName: 'Computer Fundamentals',
      status: 'DRAFT',
    ),
  ];

  @override
  Future<void> uploadTeacherMaterial({
    required String subjectOfferingId,
    required String title,
    String? description,
    required String status,
    required Uint8List fileBytes,
    required String filename,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    onSendProgress?.call(fileBytes.length, fileBytes.length);
    if (failUploadOnce) {
      failUploadOnce = false;
      throw StateError('Upload unavailable');
    }
    uploadedMaterialTitle = title;
  }

  @override
  Future<void> updateTeacherMaterialStatus({
    required String materialId,
    required String status,
  }) async {
    updatedMaterialStatus = status;
  }

  @override
  Future<void> submitStudentAssignment({
    required String assignmentId,
    String? textContent,
    Uint8List? fileBytes,
    String? filename,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    if (fileBytes != null) {
      onSendProgress?.call(fileBytes.length, fileBytes.length);
    }
    submittedAssignmentId = assignmentId;
    submittedAssignmentText = textContent;
    submittedAttachmentFilename = filename;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherAssignments() async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'tasg-1',
          'title': 'Lab Assignment 1',
          'status': 'PUBLISHED',
          'max_marks': '20',
          'due_at': '2026-12-10 23:59:00',
          'subject_code': 'CST-101',
          'submission_count': 1,
        },
      ];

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
  }) async {
    createdAssignmentTitle = title;
  }

  @override
  Future<void> publishTeacherAssignment(String assignmentId) async {}

  @override
  Future<void> archiveTeacherAssignment(String assignmentId) async {}

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherAssignmentSubmissions(
    String assignmentId,
  ) async => <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'sub-1',
      'status': 'SUBMITTED',
      'text_content': 'Student lab work',
      'file_name': 'lab1.pdf',
      'student_id_number': 'SAIC-CST-2501',
      'full_name': 'Amina Rahman',
    },
  ];

  @override
  Future<void> gradeTeacherSubmission({
    required String submissionId,
    required num marksAwarded,
    String? feedback,
  }) async {
    if (failGradeOnce) {
      failGradeOnce = false;
      throw StateError('Grading unavailable');
    }
    gradedSubmissionId = submissionId;
    gradedMarks = marksAwarded;
  }

  @override
  Future<Map<String, dynamic>> fetchSubmissionDownload(
    String submissionId,
  ) async => <String, dynamic>{
    'downloadUrl': '/api/v1/storage/download?sig=demo',
    'filename': 'lab1.pdf',
  };

  @override
  Future<List<StudentExamResultDto>> fetchStudentResults() async =>
      const <StudentExamResultDto>[
        StudentExamResultDto(
          examId: 'ex-1',
          title: 'Midterm Exam',
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          termName: '1st Semester',
          totalMaxMarks: 100,
          totalObtained: 84,
          percentage: 84,
          gradingConfigured: true,
          letterGrade: 'A+',
          gradePoint: 4.0,
          components: <ExamComponentResultDto>[
            ExamComponentResultDto(
              name: 'Theory',
              maxMarks: 70,
              marksObtained: 58,
            ),
            ExamComponentResultDto(
              name: 'Practical',
              maxMarks: 30,
              marksObtained: 26,
            ),
          ],
        ),
        StudentExamResultDto(
          examId: 'ex-2',
          title: 'Quiz 1 (No Grading Scale)',
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          termName: '1st Semester',
          totalMaxMarks: 20,
          totalObtained: 17,
          percentage: 85,
          gradingConfigured: false,
          letterGrade: null,
          gradePoint: null,
          components: <ExamComponentResultDto>[
            ExamComponentResultDto(
              name: 'Written',
              maxMarks: 20,
              marksObtained: 17,
            ),
          ],
        ),
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherExams() async =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'ex-1',
          'title': 'Midterm Exam',
          'status': 'DRAFT',
          'subjectOffering': <String, dynamic>{
            'subject': <String, dynamic>{
              'code': 'CST-101',
              'name': 'Computer Fundamentals',
            },
          },
        },
      ];

  @override
  Future<Map<String, dynamic>> fetchExamDetail(String examId) async =>
      <String, dynamic>{
        'id': examId,
        'title': 'Midterm Exam',
        'status': 'DRAFT',
        'section_id': 'sec-1',
        'max_marks': '70',
        'marks': <Map<String, dynamic>>[],
      };

  @override
  Future<void> submitExamMarks({
    required String examId,
    required List<Map<String, dynamic>> marks,
  }) async {
    submittedExamId = examId;
    submittedMarks = marks;
  }
}

Future<ProviderContainer> _bootPhase456App(
  WidgetTester tester, {
  required bool isTeacher,
  required _Phase456ModulesRepository modulesRepo,
  AcademicDocumentPickerFn? documentPicker,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final memoryDb = AppDatabase(NativeDatabase.memory());
  addTearDown(memoryDb.close);

  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(memoryDb),
      secureTokenStorageProvider.overrideWithValue(_TestSecureTokenStorage()),
      authRepositoryProvider.overrideWithValue(
        _Phase456AuthRepository(isTeacher: isTeacher),
      ),
      academicModulesRepositoryProvider.overrideWithValue(modulesRepo),
      if (documentPicker != null)
        academicDocumentPickerProvider.overrideWithValue(documentPicker),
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
  testWidgets(
    'Student views live routine, attendance, materials download, assignments submit, and results (configured & unconfigured)',
    (tester) async {
      final modulesRepo = _Phase456ModulesRepository();
      await _bootPhase456App(
        tester,
        isTeacher: false,
        modulesRepo: modulesRepo,
      );

      // Home shows live schedule, attendance %, and notice preview
      await tester.scrollUntilVisible(
        find.textContaining('90%'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('90%'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Midterm Schedule Published'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Midterm Schedule Published'), findsOneWidget);

      // Routine tab -> switch to Weekly view to see SUNDAY entry
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Routine'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Lab-201'), findsOneWidget);

      // Materials tab -> request download
      await tester.tap(
        find.descendant(
          of: find.byType(SaicFloatingLiquidNavBar),
          matching: find.text('Materials'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Week 1 Binary Systems'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.download));
      await tester.pumpAndSettle();
      expect(modulesRepo.requestedMaterialId, 'mat-1');

      // Navigate directly via GoRouter to /student/attendance
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go('/student/attendance');
      await tester.pumpAndSettle();
      expect(find.text('9 / 10'), findsOneWidget);

      // Navigate to /student/assignments and submit
      GoRouter.of(tester.element(find.byType(Scaffold).last))
          .go('/student/assignments');
      await tester.pumpAndSettle();
      expect(find.textContaining('Binary Conversion Lab'), findsOneWidget);
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'Completed binary worksheet',
      );
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      expect(modulesRepo.submittedAssignmentId, 'asg-1');
      expect(modulesRepo.submittedAssignmentText, 'Completed binary worksheet');

      // Navigate to /student/results -> verify both configured grade & unconfigured scale message
      GoRouter.of(tester.element(find.byType(Scaffold).last))
          .go('/student/results');
      await tester.pumpAndSettle();
      expect(find.text('CST-101 — Midterm Exam'), findsOneWidget);
      expect(find.text('A+ (4.0)'), findsOneWidget);
      expect(find.text('CST-101 — Quiz 1 (No Grading Scale)'), findsOneWidget);
      expect(
        find.textContaining('grading scale not configured'),
        findsOneWidget,
      );
    },
  );

  for (final scenario in [
    (width: 360.0, scale: 2.0, bangla: true),
    (width: 840.0, scale: 1.0, bangla: false),
  ]) {
    testWidgets('Teacher class roster adapts at ${scenario.width}px', (
      tester,
    ) async {
      final container = await _bootPhase456App(
        tester,
        isTeacher: true,
        modulesRepo: _Phase456ModulesRepository(),
      );
      tester.view.physicalSize = Size(scenario.width, 900);
      tester.platformDispatcher.textScaleFactorTestValue = scenario.scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      if (scenario.bangla) {
        container
            .read(localeControllerProvider.notifier)
            .setLocale(const Locale('bn'));
        container
            .read(themeControllerProvider.notifier)
            .setThemeMode(ThemeMode.dark);
      }
      container.read(appRouterProvider).go('/teacher/classes');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('CST-101'));
      await tester.pumpAndSettle();
      expect(find.text('Amina Rahman'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Teacher marks attendance in class sheet and enters exam marks', (
    tester,
  ) async {
    final modulesRepo = _Phase456ModulesRepository();
    await _bootPhase456App(tester, isTeacher: true, modulesRepo: modulesRepo);

    // Teacher Classes tab -> open class roster & submit attendance
    await tester.tap(
      find.descendant(
        of: find.byType(SaicFloatingLiquidNavBar),
        matching: find.byIcon(Icons.class_outlined),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('CST-101'));
    await tester.pumpAndSettle();
    expect(find.text('Amina Rahman'), findsOneWidget);
    await tester.tap(find.text('Submit Attendance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Attendance').last);
    await tester.pumpAndSettle();
    expect(modulesRepo.submittedAttendanceOfferingId, 'off-1');

    // Navigate to /teacher/exams and submit marks
    final navContext = tester.element(find.byType(Scaffold).first);
    GoRouter.of(navContext).push('/teacher/exams');
    await tester.pumpAndSettle();
    expect(find.text('Midterm Exam'), findsOneWidget);
    await tester.tap(find.text('Midterm Exam'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '61');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Marks'));
    await tester.pumpAndSettle();
    expect(modulesRepo.submittedExamId, 'ex-1');
    expect(modulesRepo.submittedMarks?.first['marksObtained'], 61);
  });

  testWidgets('Teacher can retry failed attendance without losing selections', (
    tester,
  ) async {
    final repo = _Phase456ModulesRepository()..failAttendanceOnce = true;
    await _bootPhase456App(tester, isTeacher: true, modulesRepo: repo);
    await tester.tap(
      find.descendant(
        of: find.byType(SaicFloatingLiquidNavBar),
        matching: find.byIcon(Icons.class_outlined),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('CST-101'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absent').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Attendance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Attendance').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Attendance unavailable'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);
    await tester.tap(find.text('Submit Attendance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Attendance').last);
    await tester.pumpAndSettle();
    expect(repo.submittedAttendanceOfferingId, 'off-1');
  });

  testWidgets('Teacher retains marks and feedback after grading failure', (
    tester,
  ) async {
    final repo = _Phase456ModulesRepository()..failGradeOnce = true;
    await _bootPhase456App(tester, isTeacher: true, modulesRepo: repo);
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/teacher/assignments');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submissions (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '19');
    await tester.enterText(find.byType(TextField).last, 'Well done');
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Grading unavailable'), findsOneWidget);
    expect(find.text('19'), findsOneWidget);
    expect(find.text('Well done'), findsOneWidget);
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(repo.gradedMarks, 19);
  });

  testWidgets('Teacher manages study materials upload and status changes', (
    tester,
  ) async {
    final modulesRepo = _Phase456ModulesRepository();
    await _bootPhase456App(
      tester,
      isTeacher: true,
      modulesRepo: modulesRepo,
      documentPicker: () async => PickedAcademicDocument(
        bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
        filename: 'chapter2.pdf',
      ),
    );

    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/teacher/materials');
    await tester.pumpAndSettle();
    expect(find.text('Lecture 1 Slides'), findsOneWidget);

    // Publish existing DRAFT material
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PUBLISHED').last);
    await tester.pumpAndSettle();
    expect(modulesRepo.updatedMaterialStatus, 'PUBLISHED');

    // Upload new material
    await tester.tap(find.byIcon(Icons.upload_file));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Chapter 2 Notes');
    await tester.tap(find.text('Attach File'));
    await tester.pumpAndSettle();
    expect(find.text('chapter2.pdf'), findsOneWidget);
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(modulesRepo.uploadedMaterialTitle, 'Chapter 2 Notes');
  });

  testWidgets('Teacher retries material upload with the selected file', (
    tester,
  ) async {
    final repo = _Phase456ModulesRepository()..failUploadOnce = true;
    await _bootPhase456App(
      tester,
      isTeacher: true,
      modulesRepo: repo,
      documentPicker: () async => PickedAcademicDocument(
        bytes: Uint8List.fromList([1, 2, 3]),
        filename: 'notes.pdf',
      ),
    );
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/teacher/materials');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.upload_file));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Retry notes');
    await tester.tap(find.text('Attach File'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Upload unavailable'), findsOneWidget);
    expect(find.text('Retry notes'), findsOneWidget);
    expect(find.text('notes.pdf'), findsOneWidget);
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(repo.uploadedMaterialTitle, 'Retry notes');
  });

  testWidgets('Teacher creates assignment and grades student submission', (
    tester,
  ) async {
    final modulesRepo = _Phase456ModulesRepository();
    await _bootPhase456App(tester, isTeacher: true, modulesRepo: modulesRepo);

    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .go('/teacher/assignments');
    await tester.pumpAndSettle();
    expect(find.text('CST-101 — Lab Assignment 1'), findsOneWidget);

    // Open submissions & grade
    await tester.tap(find.text('Submissions (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Amina Rahman (SAIC-CST-2501)'), findsOneWidget);
    await tester.tap(find.text('Grade'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '19');
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(modulesRepo.gradedSubmissionId, 'sub-1');
    expect(modulesRepo.gradedMarks, 19);

    // Create assignment
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Lab 2');
    await tester.enterText(
      find.byType(TextField).at(1),
      'Solve all exercises.',
    );
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(modulesRepo.createdAssignmentTitle, 'Lab 2');
  });

  testWidgets(
    'Student attaches supported file to assignment submission and validates errors',
    (tester) async {
      final modulesRepo = _Phase456ModulesRepository();
      int pickCount = 0;
      await _bootPhase456App(
        tester,
        isTeacher: false,
        modulesRepo: modulesRepo,
        documentPicker: () async {
          pickCount++;
          if (pickCount == 1) {
            return validateAcademicDocumentFile(
              filename: 'virus.exe',
              bytes: Uint8List.fromList(<int>[1, 2]),
            );
          }
          return PickedAcademicDocument(
            bytes: Uint8List.fromList(<int>[37, 80, 68, 70]),
            filename: 'solution.pdf',
          );
        },
      );

      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go('/student/assignments');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();

      // Unsupported extension displays error cleanly
      await tester.tap(find.text('Attach File'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Unsupported file format'), findsOneWidget);

      // Valid PDF attaches and submits
      await tester.tap(find.text('Attach File'));
      await tester.pumpAndSettle();
      expect(find.text('solution.pdf'), findsOneWidget);
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      expect(modulesRepo.submittedAssignmentId, 'asg-1');
      expect(modulesRepo.submittedAttachmentFilename, 'solution.pdf');
    },
  );
}
