import 'package:flutter/foundation.dart';

import '../network/dto/academic_module_dtos.dart';
import '../network/dto/auth_dtos.dart';
import '../permissions/app_role.dart';

enum SaicDemoRole { student, teacher }

/// Lightweight in-memory demo session for UI previewing without backend
/// authentication or verification. Cleared automatically on logout.
///
/// Demo mode is compiled into debug builds only. Release builds exclude the
/// login shortcut unless the builder explicitly opts in with
/// `--dart-define=ENABLE_DEMO=true` (never use that for store releases).
abstract final class SaicDemoSession {
  static const bool _forceDemo = bool.fromEnvironment('ENABLE_DEMO');
  static const bool enabled = kDebugMode || _forceDemo;

  static SaicDemoRole? _activeRole;

  static SaicDemoRole? get activeRole => _activeRole;
  static bool get isActive => _activeRole != null;
  static bool get isStudent => _activeRole == SaicDemoRole.student;
  static bool get isTeacher => _activeRole == SaicDemoRole.teacher;

  /// Activates a demo session. Returns false when demo mode is disabled in
  /// this build so callers can fail closed.
  static bool activate(SaicDemoRole role) {
    if (!enabled) {
      return false;
    }
    _activeRole = role;
    return true;
  }

  static void clear() {
    _activeRole = null;
  }

  static UserSummaryDto userFor(SaicDemoRole role) {
    switch (role) {
      case SaicDemoRole.student:
        return const UserSummaryDto(
          id: 'demo-student-001',
          email: 'student.demo@example.com',
          fullName: 'Md. Sakib Hasan',
          phone: '+8801700000000',
          accountStatus: 'VERIFIED',
          roles: <String>['STUDENT'],
          permissions: <String>[
            'student.profile.read',
            'routine.read',
            'attendance.read',
            'assignment.read',
            'resource.read',
            'notice.read',
            'result.read',
          ],
          studentIdNumber: 'SIMT-2025-002',
          uniqueId: 'SIMT-2025-002',
          departmentCode: 'CST',
          departmentName: 'Computer Science & Technology',
          sessionCode: '2025-26',
          branchName: 'Mirpur-14 Main Campus',
          bloodGroup: 'O+',
        );
      case SaicDemoRole.teacher:
        return const UserSummaryDto(
          id: 'demo-teacher-001',
          email: 'teacher.demo@example.com',
          fullName: 'Engr. Arifur Rahman',
          phone: '+8801700000000',
          accountStatus: 'VERIFIED',
          roles: <String>['TEACHER', 'GUIDE_TEACHER'],
          permissions: <String>[
            AppPermissions.attendanceManage,
            AppPermissions.attendanceRead,
            AppPermissions.assignmentCreate,
            AppPermissions.assignmentGrade,
            'resource.manage',
            'routine.read',
            'notice.read',
          ],
          uniqueId: 'FAC-CST-104',
          departmentCode: 'CST',
          departmentName: 'Computer Science & Technology',
          branchName: 'Mirpur-14 Main Campus',
          designation: 'Senior Lecturer',
          bloodGroup: 'B+',
        );
    }
  }

  static StudentAcademicOverviewDto get studentOverview =>
      const StudentAcademicOverviewDto(
        studentIdNumber: 'SIMT-2025-002',
        verifiedStudentIdNumber: 'SIMT-2025-002',
        programName: 'Diploma in Engineering',
        departmentName: 'Computer Science & Technology',
        sessionName: '2025-26',
        termName: '4th Semester',
        batchName: 'CST-25',
        sectionName: 'A',
        subjectOfferings: <StudentSubjectOfferingDto>[
          StudentSubjectOfferingDto(
            id: 'demo-off-1',
            subjectCode: 'CST-401',
            subjectName: 'Object Oriented Programming',
            creditHours: 4,
          ),
          StudentSubjectOfferingDto(
            id: 'demo-off-2',
            subjectCode: 'CST-402',
            subjectName: 'Database Management System',
            creditHours: 3,
          ),
          StudentSubjectOfferingDto(
            id: 'demo-off-3',
            subjectCode: 'CST-403',
            subjectName: 'Data Structure & Algorithm',
            creditHours: 4,
          ),
          StudentSubjectOfferingDto(
            id: 'demo-off-4',
            subjectCode: 'CST-404',
            subjectName: 'Web Development Project',
            creditHours: 3,
          ),
        ],
      );

  static TeacherAssignmentsResponseDto get teacherAssignments =>
      const TeacherAssignmentsResponseDto(
        designation: 'Senior Lecturer',
        departmentName: 'Computer Science & Technology',
        assignments: <TeacherAssignmentItemDto>[
          TeacherAssignmentItemDto(
            id: 'demo-off-1',
            sectionId: 'demo-sec-a',
            sectionName: 'Section A',
            sectionCode: 'A',
            batchName: 'CST-25',
            subjectCode: 'CST-401',
            subjectName: 'Object Oriented Programming',
            termName: '4th Semester',
          ),
          TeacherAssignmentItemDto(
            id: 'demo-off-2',
            sectionId: 'demo-sec-b',
            sectionName: 'Section B',
            sectionCode: 'B',
            batchName: 'CST-25',
            subjectCode: 'CST-402',
            subjectName: 'Database Management System',
            termName: '4th Semester',
          ),
          TeacherAssignmentItemDto(
            id: 'demo-off-3',
            sectionId: 'demo-sec-a',
            sectionName: 'Section A',
            sectionCode: 'A',
            batchName: 'CST-24',
            subjectCode: 'CST-601',
            subjectName: 'Mobile Application Development',
            termName: '6th Semester',
          ),
        ],
      );

  static List<Map<String, dynamic>> get teacherClassRoster =>
      const <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'demo-stu-1',
          'studentIdNumber': 'SIMT-2025-001',
          'fullName': 'Tanvir Ahmed',
          'email': 'tanvir.ahmed@example.com',
          'accountStatus': 'VERIFIED',
        },
        <String, dynamic>{
          'id': 'demo-stu-2',
          'studentIdNumber': 'SIMT-2025-002',
          'fullName': 'Md. Sakib Hasan',
          'email': 'student.demo@example.com',
          'accountStatus': 'VERIFIED',
        },
        <String, dynamic>{
          'id': 'demo-stu-3',
          'studentIdNumber': 'SIMT-2025-003',
          'fullName': 'Nusrat Jahan',
          'email': 'nusrat.jahan@example.com',
          'accountStatus': 'VERIFIED',
        },
        <String, dynamic>{
          'id': 'demo-stu-4',
          'studentIdNumber': 'SIMT-2025-004',
          'fullName': 'Mahmudul Islam',
          'email': 'mahmudul.islam@example.com',
          'accountStatus': 'VERIFIED',
        },
      ];

  static String _todayWeekday() {
    switch (DateTime.now().weekday) {
      case DateTime.saturday:
        return 'SATURDAY';
      case DateTime.sunday:
        return 'SUNDAY';
      case DateTime.monday:
        return 'MONDAY';
      case DateTime.tuesday:
        return 'TUESDAY';
      case DateTime.wednesday:
        return 'WEDNESDAY';
      case DateTime.thursday:
        return 'THURSDAY';
      default:
        return 'FRIDAY';
    }
  }

  static List<RoutineEntryDto> get routineEntries {
    final today = _todayWeekday();
    final nextDay = today == 'SUNDAY' ? 'MONDAY' : 'SUNDAY';
    return <RoutineEntryDto>[
      RoutineEntryDto(
        id: 'demo-rt-1',
        weekday: today,
        startTime: '09:30',
        endTime: '11:00',
        room: 'Lab 302 (CST)',
        subjectCode: 'CST-401',
        subjectName: 'Object Oriented Programming',
        teacherName: 'Engr. Arifur Rahman',
        sectionName: 'CST-25 (A)',
      ),
      RoutineEntryDto(
        id: 'demo-rt-2',
        weekday: today,
        startTime: '11:15',
        endTime: '12:45',
        room: 'Room 405',
        subjectCode: 'CST-402',
        subjectName: 'Database Management System',
        teacherName: 'Farhana Akter',
        sectionName: 'CST-25 (A)',
      ),
      RoutineEntryDto(
        id: 'demo-rt-3',
        weekday: today,
        startTime: '14:00',
        endTime: '15:30',
        room: 'Lab 204',
        subjectCode: 'CST-403',
        subjectName: 'Data Structure & Algorithm',
        teacherName: 'Md. Kamrul Hasan',
        sectionName: 'CST-25 (A)',
      ),
      RoutineEntryDto(
        id: 'demo-rt-4',
        weekday: nextDay,
        startTime: '10:00',
        endTime: '11:30',
        room: 'Lab 301',
        subjectCode: 'CST-404',
        subjectName: 'Web Development Project',
        teacherName: 'Engr. Arifur Rahman',
        sectionName: 'CST-25 (A)',
      ),
    ];
  }

  static StudentAttendanceSummaryDto get studentAttendance =>
      const StudentAttendanceSummaryDto(
        totalSessions: 40,
        attendedSessions: 35,
        percentage: 88,
        subjects: <StudentSubjectAttendanceDto>[
          StudentSubjectAttendanceDto(
            subjectOfferingId: 'demo-off-1',
            subjectCode: 'CST-401',
            subjectName: 'Object Oriented Programming',
            total: 12,
            present: 11,
            late: 0,
            absent: 1,
            excused: 0,
            percentage: 92,
          ),
          StudentSubjectAttendanceDto(
            subjectOfferingId: 'demo-off-2',
            subjectCode: 'CST-402',
            subjectName: 'Database Management System',
            total: 10,
            present: 8,
            late: 1,
            absent: 1,
            excused: 0,
            percentage: 90,
          ),
          StudentSubjectAttendanceDto(
            subjectOfferingId: 'demo-off-3',
            subjectCode: 'CST-403',
            subjectName: 'Data Structure & Algorithm',
            total: 10,
            present: 8,
            late: 0,
            absent: 2,
            excused: 0,
            percentage: 80,
          ),
          StudentSubjectAttendanceDto(
            subjectOfferingId: 'demo-off-4',
            subjectCode: 'CST-404',
            subjectName: 'Web Development Project',
            total: 8,
            present: 7,
            late: 0,
            absent: 1,
            excused: 0,
            percentage: 88,
          ),
        ],
        recentRecords: <Map<String, dynamic>>[
          <String, dynamic>{
            'sessionDate': '2026-12-24',
            'subjectCode': 'CST-401',
            'subjectName': 'Object Oriented Programming',
            'status': 'PRESENT',
          },
          <String, dynamic>{
            'sessionDate': '2026-12-23',
            'subjectCode': 'CST-402',
            'subjectName': 'Database Management System',
            'status': 'PRESENT',
          },
          <String, dynamic>{
            'sessionDate': '2026-12-22',
            'subjectCode': 'CST-403',
            'subjectName': 'Data Structure & Algorithm',
            'status': 'LATE',
          },
        ],
      );

  static List<StudentAssignmentDto> get studentAssignments {
    final dueSoon = DateTime.now()
        .add(const Duration(days: 3))
        .toUtc()
        .toIso8601String();
    final dueNextWeek = DateTime.now()
        .add(const Duration(days: 7))
        .toUtc()
        .toIso8601String();
    return <StudentAssignmentDto>[
      StudentAssignmentDto(
        id: 'demo-asg-1',
        title: 'OOP Polymorphism & Interfaces Lab',
        instructions: 'Submit a Dart/Java project demonstrating abstract classes and polymorphism.',
        dueAtUtc: dueSoon,
        maxMarks: 20,
        allowResubmission: true,
        subjectCode: 'CST-401',
        subjectName: 'Object Oriented Programming',
      ),
      StudentAssignmentDto(
        id: 'demo-asg-2',
        title: 'ER Diagram & 3NF Normalization',
        instructions: 'Design a normalized MySQL schema for a college library management system.',
        dueAtUtc: dueNextWeek,
        maxMarks: 25,
        allowResubmission: false,
        subjectCode: 'CST-402',
        subjectName: 'Database Management System',
        mySubmission: const AssignmentSubmissionDto(
          id: 'demo-sub-1',
          status: 'GRADED',
          attemptCount: 1,
          marksAwarded: 23,
          feedback: 'Clean schema design and well-structured foreign keys.',
        ),
      ),
    ];
  }

  static List<StudentExamResultDto> get studentResults =>
      const <StudentExamResultDto>[
        StudentExamResultDto(
          examId: 'demo-exam-1',
          title: 'Midterm Assessment — Fall 2026',
          subjectCode: 'CST-401',
          subjectName: 'Object Oriented Programming',
          termName: '4th Semester',
          totalMaxMarks: 100,
          totalObtained: 86,
          percentage: 86,
          gradingConfigured: true,
          letterGrade: 'A+',
          gradePoint: 4.0,
          examDate: '2026-11-12',
          components: <ExamComponentResultDto>[
            ExamComponentResultDto(
              name: 'Theory Written',
              maxMarks: 60,
              marksObtained: 51,
            ),
            ExamComponentResultDto(
              name: 'Lab Practical',
              maxMarks: 40,
              marksObtained: 35,
            ),
          ],
        ),
        StudentExamResultDto(
          examId: 'demo-exam-2',
          title: 'Midterm Assessment — Fall 2026',
          subjectCode: 'CST-402',
          subjectName: 'Database Management System',
          termName: '4th Semester',
          totalMaxMarks: 100,
          totalObtained: 79,
          percentage: 79,
          gradingConfigured: true,
          letterGrade: 'A',
          gradePoint: 3.75,
          examDate: '2026-11-15',
          components: <ExamComponentResultDto>[
            ExamComponentResultDto(
              name: 'Theory Written',
              maxMarks: 60,
              marksObtained: 47,
            ),
            ExamComponentResultDto(
              name: 'Lab Practical',
              maxMarks: 40,
              marksObtained: 32,
            ),
          ],
        ),
      ];

  static List<StudentExamScheduleDto> get studentExams {
    final exam1 = DateTime.now()
        .add(const Duration(days: 10))
        .toUtc()
        .toIso8601String();
    final exam2 = DateTime.now()
        .add(const Duration(days: 13))
        .toUtc()
        .toIso8601String();
    return <StudentExamScheduleDto>[
      StudentExamScheduleDto(
        id: 'demo-sched-1',
        title: 'Semester Final Examination',
        subjectCode: 'CST-401',
        subjectName: 'Object Oriented Programming',
        termName: '4th Semester',
        sectionName: 'CST-25 (A)',
        examDateUtc: exam1,
        venue: 'Exam Hall B — 3rd Floor',
      ),
      StudentExamScheduleDto(
        id: 'demo-sched-2',
        title: 'Semester Final Examination',
        subjectCode: 'CST-402',
        subjectName: 'Database Management System',
        termName: '4th Semester',
        sectionName: 'CST-25 (A)',
        examDateUtc: exam2,
        venue: 'Exam Hall A — 2nd Floor',
      ),
    ];
  }

  static List<StudyMaterialDto> get studyMaterials => const <StudyMaterialDto>[
    StudyMaterialDto(
      id: 'demo-mat-1',
      subjectOfferingId: 'demo-off-1',
      title: 'Week 6 — Abstraction & SOLID Principles',
      description: 'Complete slide deck and annotated code examples.',
      originalFilename: 'CST401_Week6_SOLID.pdf',
      mimeType: 'application/pdf',
      sizeBytes: 1480200,
      subjectCode: 'CST-401',
      subjectName: 'Object Oriented Programming',
    ),
    StudyMaterialDto(
      id: 'demo-mat-2',
      subjectOfferingId: 'demo-off-2',
      title: 'SQL Joins, Indexing & Query Optimization',
      description: 'Lab handbook with practice queries for MySQL 8.',
      originalFilename: 'CST402_SQL_Optimization.pdf',
      mimeType: 'application/pdf',
      sizeBytes: 985400,
      subjectCode: 'CST-402',
      subjectName: 'Database Management System',
    ),
    StudyMaterialDto(
      id: 'demo-mat-3',
      subjectOfferingId: 'demo-off-3',
      title: 'Trees, Graphs & Shortest Path Notes',
      description: 'Handout for BFS, DFS, and Dijkstra algorithms.',
      originalFilename: 'CST403_Graphs_Notes.pdf',
      mimeType: 'application/pdf',
      sizeBytes: 2150000,
      subjectCode: 'CST-403',
      subjectName: 'Data Structure & Algorithm',
    ),
  ];

  static List<NoticeDto> get notices => <NoticeDto>[
    NoticeDto(
      id: 'demo-notice-1',
      title: 'Semester Final Exam Form Fill-up Schedule',
      body: 'All verified Diploma in Engineering students are requested to complete their 4th Semester exam form fill-up by the end of this month through the academic office.',
      priority: 'URGENT',
      audienceType: 'INSTITUTION',
      publishedAtUtc: DateTime.now()
          .subtract(const Duration(hours: 3))
          .toUtc()
          .toIso8601String(),
    ),
    NoticeDto(
      id: 'demo-notice-2',
      title: 'CST Department Software Exhibition & Project Fair',
      body: 'Teams from CST-24 and CST-25 batches can register their capstone and mobile app prototypes at Lab 302 before Thursday 3:00 PM.',
      priority: 'HIGH',
      audienceType: 'DEPARTMENT',
      publishedAtUtc: DateTime.now()
          .subtract(const Duration(days: 1))
          .toUtc()
          .toIso8601String(),
    ),
  ];

  static List<TeacherDirectoryItemDto> get teacherDirectory =>
      const <TeacherDirectoryItemDto>[
        TeacherDirectoryItemDto(
          id: 'demo-tea-1',
          fullName: 'Engr. Arifur Rahman',
          designation: 'Senior Lecturer',
          qualification: 'B.Sc. in CSE',
          departmentCode: 'CST',
          departmentName: 'Computer Science & Technology',
          assignedSubjects: <TeacherAssignedSubjectDto>[
            TeacherAssignedSubjectDto(
              subjectCode: 'CST-401',
              subjectName: 'Object Oriented Programming',
              sectionName: 'CST-25 (A)',
              termName: '4th Semester',
            ),
          ],
        ),
        TeacherDirectoryItemDto(
          id: 'demo-tea-2',
          fullName: 'Farhana Akter',
          designation: 'Lecturer',
          qualification: 'M.Sc. in CS',
          departmentCode: 'CST',
          departmentName: 'Computer Science & Technology',
          assignedSubjects: <TeacherAssignedSubjectDto>[
            TeacherAssignedSubjectDto(
              subjectCode: 'CST-402',
              subjectName: 'Database Management System',
              sectionName: 'CST-25 (A)',
              termName: '4th Semester',
            ),
          ],
        ),
        TeacherDirectoryItemDto(
          id: 'demo-tea-3',
          fullName: 'Md. Kamrul Hasan',
          designation: 'Chief Instructor',
          qualification: 'M.Sc. in Software Engineering',
          departmentCode: 'CST',
          departmentName: 'Computer Science & Technology',
          assignedSubjects: <TeacherAssignedSubjectDto>[
            TeacherAssignedSubjectDto(
              subjectCode: 'CST-403',
              subjectName: 'Data Structure & Algorithm',
              sectionName: 'CST-25 (A)',
              termName: '4th Semester',
            ),
          ],
        ),
      ];

  static List<Map<String, dynamic>> get teacherAssignmentMaps =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'demo-asg-1',
          'title': 'OOP Polymorphism & Interfaces Lab',
          'instructions':
              'Submit a Dart/Java project demonstrating abstract classes.',
          'dueAtUtc': DateTime.now()
              .add(const Duration(days: 3))
              .toUtc()
              .toIso8601String(),
          'maxMarks': 20,
          'status': 'PUBLISHED',
          'subjectCode': 'CST-401',
          'subjectName': 'Object Oriented Programming',
          'sectionName': 'CST-25 (A)',
        },
      ];

  static List<Map<String, dynamic>> get teacherExamMaps =>
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'demo-exam-1',
          'title': 'Midterm Assessment — Fall 2026',
          'subjectCode': 'CST-401',
          'subjectName': 'Object Oriented Programming',
          'sectionName': 'CST-25 (A)',
          'status': 'PUBLISHED',
        },
      ];
}
