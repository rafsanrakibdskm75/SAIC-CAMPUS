import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/demo/saic_demo_session.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/storage/secure_token_storage.dart';

typedef StudentLookupFn = Future<StudentLookupResult> Function(
  String studentIdNumber,
);

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code = 'AUTH_ERROR'});
  final String message;
  final String code;

  @override
  String toString() => message;
}

class StudentLookupResult {
  const StudentLookupResult({
    required this.found,
    required this.alreadyRegistered,
    this.student,
  });

  final bool found;
  final bool alreadyRegistered;
  final Map<String, dynamic>? student;

  factory StudentLookupResult.fromJson(Map<String, dynamic> json) {
    return StudentLookupResult(
      found: json['found'] == true,
      alreadyRegistered: json['alreadyRegistered'] == true,
      student: json['student'] as Map<String, dynamic>?,
    );
  }
}

class StudentRegistrationInput {
  const StudentRegistrationInput({
    required this.fullName,
    required this.email,
    required this.phone,
    required this.password,
    required this.studentIdNumber,
    required this.programId,
    required this.departmentId,
    required this.sessionId,
    this.sessionCode,
    this.termId,
    this.batchId,
    this.sectionId,
    this.branchId,
    this.bloodGroup,
    this.collegeIdBytes,
    this.collegeIdFilename,
    this.avatarBytes,
    this.avatarFilename,
  });

  final String fullName;
  final String email;
  final String phone;
  final String password;
  final String studentIdNumber;
  final String programId;
  final String departmentId;
  final String sessionId;
  final String? sessionCode;
  final String? termId;
  final String? batchId;
  final String? sectionId;
  final String? branchId;
  final String? bloodGroup;
  final Uint8List? collegeIdBytes;
  final String? collegeIdFilename;
  final Uint8List? avatarBytes;
  final String? avatarFilename;
}

abstract interface class AuthRepository {
  Future<UserSummaryDto?> restoreSession();
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  });
  Future<void> logout();
  Future<AcademicCatalogDto> fetchAcademicCatalog();
  Future<void> registerStudent(StudentRegistrationInput input);
  Future<VerificationStatusDto> fetchVerificationStatus();
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  });
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview();
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments();
  Future<List<Map<String, dynamic>>> fetchTeacherClassRoster(String sectionId);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._dio, this._tokenStorage);

  final Dio _dio;
  final SecureTokenStorage _tokenStorage;

  Never _rethrowDio(DioException error) {
    final classified = classifyDioException(error);
    throw AuthFailure(classified.message, code: classified.code);
  }

  @override
  Future<UserSummaryDto?> restoreSession() async {
    if (SaicDemoSession.isActive) {
      return SaicDemoSession.userFor(SaicDemoSession.activeRole!);
    }
    try {
      final token = await _tokenStorage.readAccessToken();
      if (token == null || token.isEmpty) {
        return null;
      }
      final res = await _dio.get<Map<String, dynamic>>('/auth/me');
      final data = res.data?['data'] as Map<String, dynamic>?;
      final userJson = data?['user'] as Map<String, dynamic>?;
      if (userJson == null) {
        return null;
      }
      final parsed = UserSummaryDto.fromJson(userJson);
      await _tokenStorage.saveCachedUserJson(jsonEncode(parsed.toJson()));
      return parsed;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        await _tokenStorage.clearTokens();
        _rethrowDio(error);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: <String, dynamic>{
          'email': email.trim(),
          'identifier': email.trim(),
          'password': password,
          // Mobile keeps users signed in across app restarts; the backend
          // defaults rememberMe to false for web sessions.
          'rememberMe': true,
          if (totpCode != null && totpCode.isNotEmpty) 'totpCode': totpCode,
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>;
      final parsed = AuthLoginResponseDto.fromJson(data);
      await _tokenStorage.saveTokens(
        accessToken: parsed.accessToken,
        refreshToken: parsed.refreshToken,
      );
      await _tokenStorage.saveCachedUserJson(jsonEncode(parsed.user.toJson()));
      return parsed.user;
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }

  @override
  Future<void> logout() async {
    try {
      final refreshToken = await _tokenStorage.readRefreshToken();
      await _dio.post<void>(
        '/auth/logout',
        data: <String, dynamic>{
          if (refreshToken != null && refreshToken.isNotEmpty)
            'refreshToken': refreshToken,
        },
      );
    } catch (_) {
      // Best-effort remote logout; local token wipe always executes.
    } finally {
      try {
        await _tokenStorage.clearTokens();
      } catch (_) {
        // Ignore platform storage teardown errors in headless environments.
      }
    }
  }

  @override
  Future<AcademicCatalogDto> fetchAcademicCatalog() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/academics/catalog');
      final data = res.data?['data'] as Map<String, dynamic>;
      return AcademicCatalogDto.fromJson(data);
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }

  @override
  Future<void> registerStudent(StudentRegistrationInput input) async {
    try {
      final form = FormData.fromMap(<String, dynamic>{
        'fullName': input.fullName.trim(),
        'email': input.email.trim(),
        'phone': input.phone.trim(),
        'password': input.password,
        'studentIdNumber': input.studentIdNumber.trim(),
        'programId': input.programId,
        'departmentId': input.departmentId,
        if (input.sessionId.isNotEmpty) 'sessionId': input.sessionId,
        if (input.sessionCode != null && input.sessionCode!.isNotEmpty)
          'sessionCode': input.sessionCode,
        if (input.termId != null && input.termId!.isNotEmpty)
          'termId': input.termId,
        if (input.batchId != null && input.batchId!.isNotEmpty)
          'batchId': input.batchId,
        if (input.sectionId != null && input.sectionId!.isNotEmpty)
          'sectionId': input.sectionId,
        if (input.branchId != null && input.branchId!.isNotEmpty)
          'branchId': input.branchId,
        if (input.bloodGroup != null && input.bloodGroup!.isNotEmpty)
          'bloodGroup': input.bloodGroup,
        if (input.collegeIdBytes != null && input.collegeIdFilename != null)
          'collegeIdImage': MultipartFile.fromBytes(
            input.collegeIdBytes!,
            filename: input.collegeIdFilename!,
          ),
        if (input.avatarBytes != null && input.avatarFilename != null)
          'avatar': MultipartFile.fromBytes(
            input.avatarBytes!,
            filename: input.avatarFilename!,
          ),
      });
      await _dio.post<Map<String, dynamic>>(
        '/auth/register/student',
        data: form,
      );
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }

  @override
  Future<VerificationStatusDto> fetchVerificationStatus() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/verification/status');
      final data = res.data?['data'] as Map<String, dynamic>;
      return VerificationStatusDto.fromJson(data);
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) async {
    try {
      final form = FormData.fromMap(<String, dynamic>{
        if (studentIdNumber != null && studentIdNumber.trim().isNotEmpty)
          'studentIdNumber': studentIdNumber.trim(),
        if (collegeIdBytes != null)
          'collegeIdImage': MultipartFile.fromBytes(
            collegeIdBytes,
            filename: filename ?? 'college-id.png',
          ),
      });
      await _dio.post<Map<String, dynamic>>(
        '/verification/resubmit',
        data: form,
      );
      return await fetchVerificationStatus();
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async {
    if (SaicDemoSession.isActive) {
      return SaicDemoSession.studentOverview;
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>('/students/me/academic');
      final data = res.data?['data'] as Map<String, dynamic>;
      return StudentAcademicOverviewDto.fromJson(data);
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }

  @override
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments() async {
    if (SaicDemoSession.isActive) {
      return SaicDemoSession.teacherAssignments;
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/teachers/me/assignments',
      );
      final data = res.data?['data'] as Map<String, dynamic>;
      return TeacherAssignmentsResponseDto.fromJson(data);
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherClassRoster(
    String sectionId,
  ) async {
    if (SaicDemoSession.isActive) {
      return SaicDemoSession.teacherClassRoster;
    }
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/teachers/me/classes/$sectionId',
      );
      final data = res.data?['data'] as Map<String, dynamic>;
      final rawStudents =
          data['students'] as List<dynamic>? ?? const <dynamic>[];
      return rawStudents.cast<Map<String, dynamic>>();
    } on DioException catch (error) {
      _rethrowDio(error);
    }
  }
}
