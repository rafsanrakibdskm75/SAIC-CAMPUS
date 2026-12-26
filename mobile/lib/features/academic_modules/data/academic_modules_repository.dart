import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/demo/saic_demo_session.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/academic_module_dtos.dart';
import '../../authentication/data/auth_repository.dart';
import 'academic_modules_cache.dart';

abstract interface class AcademicModulesRepository {
  Future<List<RoutineEntryDto>> fetchStudentRoutine();
  Future<List<RoutineEntryDto>> fetchTeacherRoutine();
  Future<StudentAttendanceSummaryDto> fetchStudentAttendance();
  Future<void> submitTeacherAttendance({
    required String subjectOfferingId,
    required String sessionDate,
    required List<Map<String, dynamic>> records,
    String? notes,
  });
  Future<List<NoticeDto>> fetchStudentNotices();
  Future<List<NoticeDto>> fetchTeacherNotices();
  Future<Map<String, dynamic>> fetchNoticeDownload(String noticeId);
  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  );
  Future<CachedResourceResult<StudentAttendanceSummaryDto>>
  fetchStudentAttendanceCached(String userId);
  Future<CachedResourceResult<List<NoticeDto>>> fetchStudentNoticesCached(
    String userId,
  );
  Future<List<StudyMaterialDto>> fetchStudentMaterials({
    String? subjectOfferingId,
  });
  Future<List<StudyMaterialDto>> fetchTeacherMaterials({
    String? subjectOfferingId,
  });
  Future<void> uploadTeacherMaterial({
    required String subjectOfferingId,
    required String title,
    String? description,
    required String status,
    required Uint8List fileBytes,
    required String filename,
    void Function(int sent, int total)? onSendProgress,
  });
  Future<void> updateTeacherMaterialStatus({
    required String materialId,
    required String status,
  });
  Future<Map<String, dynamic>> fetchMaterialDownload(String materialId);
  Future<List<StudentAssignmentDto>> fetchStudentAssignments();
  Future<void> submitStudentAssignment({
    required String assignmentId,
    String? textContent,
    Uint8List? fileBytes,
    String? filename,
    void Function(int sent, int total)? onSendProgress,
  });
  Future<List<Map<String, dynamic>>> fetchTeacherAssignments();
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
  });
  Future<void> publishTeacherAssignment(String assignmentId);
  Future<void> archiveTeacherAssignment(String assignmentId);
  Future<List<Map<String, dynamic>>> fetchTeacherAssignmentSubmissions(
    String assignmentId,
  );
  Future<void> gradeTeacherSubmission({
    required String submissionId,
    required num marksAwarded,
    String? feedback,
  });
  Future<void> reviewTeacherSubmission({
    required String submissionId,
    required String status,
    String? feedback,
  });
  Future<Map<String, dynamic>> fetchSubmissionDownload(String submissionId);
  Future<List<StudentExamResultDto>> fetchStudentResults();
  Future<List<StudentExamScheduleDto>> fetchStudentExams();
  Future<List<TeacherDirectoryItemDto>> fetchStudentTeachers({
    String? departmentId,
    String? search,
  });
  Future<void> updateMyPhone(String phone);
  Future<void> changeMyPassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<List<Map<String, dynamic>>> fetchTeacherExams();
  Future<Map<String, dynamic>> fetchExamDetail(String examId);
  Future<void> submitExamMarks({
    required String examId,
    required List<Map<String, dynamic>> marks,
  });
}

class ApiAcademicModulesRepository implements AcademicModulesRepository {
  ApiAcademicModulesRepository(this._dio, [AppDatabase? db])
    : _cache = AcademicModulesCache(_dio, db);

  final Dio _dio;
  final AcademicModulesCache _cache;

  Never _rethrow(DioException error) {
    final classified = classifyDioException(error);
    throw AuthFailure(classified.message, code: classified.code);
  }

  /// Extracts a JSON list from `res.data['data']` whether the backend returns a
  /// direct array or an object envelope (`{ items: [...] }`, `{ results: [...] }`).
  List<dynamic> _extractList(
    Object? rawData, [
    List<String> keys = const <String>['items', 'results', 'records'],
  ]) {
    if (rawData is List<dynamic>) {
      return rawData;
    }
    if (rawData is Map<String, dynamic>) {
      for (final key in keys) {
        final candidate = rawData[key];
        if (candidate is List<dynamic>) {
          return candidate;
        }
      }
    }
    return const <dynamic>[];
  }

  @override
  Future<List<RoutineEntryDto>> fetchStudentRoutine() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.routineEntries;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/routine');
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(RoutineEntryDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<RoutineEntryDto>> fetchTeacherRoutine() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.routineEntries;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/teachers/me/routine');
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(RoutineEntryDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<StudentAttendanceSummaryDto> fetchStudentAttendance() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.studentAttendance;
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/students/me/attendance',
      );
      final data =
          res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
      return StudentAttendanceSummaryDto.fromJson(data);
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> submitTeacherAttendance({
    required String subjectOfferingId,
    required String sessionDate,
    required List<Map<String, dynamic>> records,
    String? notes,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/teachers/me/attendance/sessions',
        data: <String, dynamic>{
          'subjectOfferingId': subjectOfferingId,
          'sessionDate': sessionDate,
          if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          'records': records,
        },
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<NoticeDto>> fetchStudentNotices() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.notices;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/notices');
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(NoticeDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<NoticeDto>> fetchTeacherNotices() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.notices;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/teachers/me/notices');
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(NoticeDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<StudyMaterialDto>> fetchStudentMaterials({
    String? subjectOfferingId,
  }) async {
    if (SaicDemoSession.isActive) {
      final all = SaicDemoSession.studyMaterials;
      if (subjectOfferingId == null || subjectOfferingId.isEmpty) return all;
      return all.where((m) => m.subjectOfferingId == subjectOfferingId).toList();
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/students/me/materials',
        queryParameters: subjectOfferingId != null
            ? <String, dynamic>{'subjectOfferingId': subjectOfferingId}
            : null,
      );
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(StudyMaterialDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<StudyMaterialDto>> fetchTeacherMaterials({
    String? subjectOfferingId,
  }) async {
    if (SaicDemoSession.isActive) {
      final all = SaicDemoSession.studyMaterials;
      if (subjectOfferingId == null || subjectOfferingId.isEmpty) return all;
      return all.where((m) => m.subjectOfferingId == subjectOfferingId).toList();
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/teachers/me/materials',
        queryParameters: subjectOfferingId != null
            ? <String, dynamic>{'subjectOfferingId': subjectOfferingId}
            : null,
      );
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(StudyMaterialDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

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
    try {
      final form = FormData.fromMap(<String, dynamic>{
        'subjectOfferingId': subjectOfferingId,
        'title': title.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'status': status,
        'file': MultipartFile.fromBytes(fileBytes, filename: filename),
      });
      await _dio.post<Map<String, dynamic>>(
        '/teachers/me/materials',
        data: form,
        onSendProgress: onSendProgress,
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> updateTeacherMaterialStatus({
    required String materialId,
    required String status,
  }) async {
    try {
      await _dio.patch<Map<String, dynamic>>(
        '/teachers/me/materials/$materialId/status',
        data: <String, dynamic>{'status': status},
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<Map<String, dynamic>> fetchMaterialDownload(String materialId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/materials/$materialId/download',
      );
      return res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<StudentAssignmentDto>> fetchStudentAssignments() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.studentAssignments;
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/students/me/assignments',
      );
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(StudentAssignmentDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> submitStudentAssignment({
    required String assignmentId,
    String? textContent,
    Uint8List? fileBytes,
    String? filename,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    try {
      final form = FormData.fromMap(<String, dynamic>{
        if (textContent != null && textContent.trim().isNotEmpty)
          'textContent': textContent.trim(),
        if (fileBytes != null)
          'file': MultipartFile.fromBytes(
            fileBytes,
            filename: filename ?? 'submission.pdf',
          ),
      });
      await _dio.post<Map<String, dynamic>>(
        '/students/me/assignments/$assignmentId/submit',
        data: form,
        onSendProgress: onSendProgress,
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherAssignments() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.teacherAssignmentMaps;
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/teachers/me/assignments/list',
      );
      final raw = _extractList(res.data?['data']);
      return raw.whereType<Map<String, dynamic>>().toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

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
    try {
      final form = FormData.fromMap(<String, dynamic>{
        'subjectOfferingId': subjectOfferingId,
        'title': title.trim(),
        'instructions': instructions.trim(),
        'dueAtUtc': dueAtUtc,
        'maxMarks': maxMarks,
        'status': status,
        if (fileBytes != null)
          'file': MultipartFile.fromBytes(
            fileBytes,
            filename: filename ?? 'assignment.pdf',
          ),
      });
      await _dio.post<Map<String, dynamic>>(
        '/teachers/me/assignments',
        data: form,
        onSendProgress: onSendProgress,
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> publishTeacherAssignment(String assignmentId) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/teachers/me/assignments/$assignmentId/publish',
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> archiveTeacherAssignment(String assignmentId) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/teachers/me/assignments/$assignmentId/archive',
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherAssignmentSubmissions(
    String assignmentId,
  ) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/teachers/me/assignments/$assignmentId/submissions',
      );
      final raw = _extractList(res.data?['data']);
      return raw.whereType<Map<String, dynamic>>().toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> gradeTeacherSubmission({
    required String submissionId,
    required num marksAwarded,
    String? feedback,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/teachers/me/submissions/$submissionId/grade',
        data: <String, dynamic>{
          'marksAwarded': marksAwarded,
          if (feedback != null && feedback.trim().isNotEmpty)
            'feedback': feedback.trim(),
        },
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<Map<String, dynamic>> fetchSubmissionDownload(
    String submissionId,
  ) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/assignments/submissions/$submissionId/download',
      );
      return res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<StudentExamResultDto>> fetchStudentResults() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.studentResults;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/results');
      final raw = _extractList(res.data?['data'], const ['results', 'items']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(StudentExamResultDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherExams() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.teacherExamMaps;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/teachers/me/exams');
      final raw = _extractList(res.data?['data']);
      return raw.whereType<Map<String, dynamic>>().toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<Map<String, dynamic>> fetchExamDetail(String examId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/exams/$examId');
      return res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> submitExamMarks({
    required String examId,
    required List<Map<String, dynamic>> marks,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/exams/$examId/marks',
        data: <String, dynamic>{'marks': marks},
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<Map<String, dynamic>> fetchNoticeDownload(String noticeId) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/notices/$noticeId/download',
      );
      return res.data?['data'] as Map<String, dynamic>? ??
          const <String, dynamic>{};
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> reviewTeacherSubmission({
    required String submissionId,
    required String status,
    String? feedback,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/teachers/me/submissions/$submissionId/review',
        data: <String, dynamic>{
          'status': status,
          if (feedback != null && feedback.trim().isNotEmpty)
            'feedback': feedback.trim(),
        },
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<StudentExamScheduleDto>> fetchStudentExams() async {
    if (SaicDemoSession.isActive) return SaicDemoSession.studentExams;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/exams');
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(StudentExamScheduleDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<List<TeacherDirectoryItemDto>> fetchStudentTeachers({
    String? departmentId,
    String? search,
  }) async {
    if (SaicDemoSession.isActive) {
      final list = SaicDemoSession.teacherDirectory;
      final q = search?.trim().toLowerCase() ?? '';
      if (q.isEmpty) return list;
      return list
          .where(
            (t) =>
                t.fullName.toLowerCase().contains(q) ||
                t.designation.toLowerCase().contains(q) ||
                t.departmentName.toLowerCase().contains(q),
          )
          .toList();
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/students/me/teachers',
        queryParameters: <String, dynamic>{
          if (departmentId != null && departmentId.isNotEmpty)
            'departmentId': departmentId,
          if (search != null && search.trim().isNotEmpty)
            'search': search.trim(),
        },
      );
      final raw = _extractList(res.data?['data']);
      return raw
          .whereType<Map<String, dynamic>>()
          .map(TeacherDirectoryItemDto.fromJson)
          .toList();
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> updateMyPhone(String phone) async {
    try {
      await _dio.patch<Map<String, dynamic>>(
        '/auth/me/profile',
        data: <String, dynamic>{'phone': phone.trim()},
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<void> changeMyPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/auth/me/change-password',
        data: <String, dynamic>{
          'currentPassword': currentPassword,
          'newPassword': newPassword,
        },
      );
    } on DioException catch (e) {
      _rethrow(e);
    }
  }

  @override
  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  ) async {
    if (SaicDemoSession.isActive) {
      return CachedResourceResult<List<RoutineEntryDto>>(
        data: SaicDemoSession.routineEntries,
      );
    }
    return _cache.fetchStudentRoutineCached(userId);
  }

  @override
  Future<CachedResourceResult<StudentAttendanceSummaryDto>>
  fetchStudentAttendanceCached(String userId) async {
    if (SaicDemoSession.isActive) {
      return CachedResourceResult<StudentAttendanceSummaryDto>(
        data: SaicDemoSession.studentAttendance,
      );
    }
    return _cache.fetchStudentAttendanceCached(userId);
  }

  @override
  Future<CachedResourceResult<List<NoticeDto>>> fetchStudentNoticesCached(
    String userId,
  ) async {
    if (SaicDemoSession.isActive) {
      return CachedResourceResult<List<NoticeDto>>(
        data: SaicDemoSession.notices,
      );
    }
    return _cache.fetchStudentNoticesCached(userId);
  }
}
