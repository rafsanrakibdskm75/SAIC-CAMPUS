import '../../config/app_config.dart';

class UserSummaryDto {
  const UserSummaryDto({
    required this.id,
    required this.email,
    required this.fullName,
    required this.accountStatus,
    required this.roles,
    required this.permissions,
    this.phone,
    this.studentIdNumber,
    this.uniqueId,
    this.avatarUrl,
    this.address,
    this.bio,
    this.dateOfBirth,
    this.bloodGroup,
    this.idCardLocked = false,
    this.departmentCode,
    this.departmentName,
    this.sessionCode,
    this.branchName,
    this.designation,
  });

  final String id;
  final String email;
  final String fullName;
  final String? phone;
  final String accountStatus;
  final List<String> roles;
  final List<String> permissions;
  final String? studentIdNumber;
  final String? uniqueId;
  final String? avatarUrl;
  final String? address;
  final String? bio;
  final String? dateOfBirth;
  final String? bloodGroup;
  final bool idCardLocked;
  final String? departmentCode;
  final String? departmentName;
  final String? sessionCode;
  final String? branchName;
  final String? designation;

  bool get isVerified => accountStatus == 'VERIFIED';
  bool get isSuperAdmin => roles.contains('SUPER_ADMIN');
  bool get isAdmin => roles.contains('ADMIN') || isSuperAdmin;
  bool get isGuideTeacher => roles.contains('GUIDE_TEACHER');
  bool get isTeacher =>
      roles.contains('TEACHER') || isGuideTeacher || isAdmin;
  bool get isStudent => roles.contains('STUDENT') && !isTeacher;

  factory UserSummaryDto.fromJson(Map<String, dynamic> json) {
    return UserSummaryDto(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['fullName'] as String,
      phone: json['phone'] as String?,
      accountStatus: json['accountStatus'] as String,
      studentIdNumber: json['studentIdNumber'] as String?,
      uniqueId: (json['uniqueId'] ?? json['studentIdNumber'] ?? json['employeeCode']) as String?,
      avatarUrl: (() {
        final raw = (json['avatarUrl'] as String?)?.trim() ?? '';
        if (raw.isEmpty) return null;
        return AppConfig.resolveMediaUri(raw).toString();
      })(),
      address: json['address'] as String?,
      bio: json['bio'] as String?,
      dateOfBirth: json['dateOfBirth'] as String?,
      bloodGroup: json['bloodGroup'] as String?,
      idCardLocked: json['idCardLocked'] == true,
      departmentCode: json['departmentCode'] as String?,
      departmentName: json['departmentName'] as String?,
      sessionCode: json['sessionCode'] as String?,
      branchName: json['branchName'] as String?,
      designation: json['designation'] as String?,
      roles: ((json['roles'] as List<dynamic>?) ?? const <dynamic>[])
          .map((e) => e as String)
          .toList(),
      permissions:
          ((json['permissions'] as List<dynamic>?) ?? const <dynamic>[])
              .map((e) => e as String)
              .toList(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'email': email,
    'fullName': fullName,
    'phone': phone,
    'accountStatus': accountStatus,
    'roles': roles,
    'permissions': permissions,
    'studentIdNumber': studentIdNumber,
    'uniqueId': uniqueId,
    'avatarUrl': avatarUrl,
    'address': address,
    'bio': bio,
    'dateOfBirth': dateOfBirth,
    'bloodGroup': bloodGroup,
    'idCardLocked': idCardLocked,
    'departmentCode': departmentCode,
    'departmentName': departmentName,
    'sessionCode': sessionCode,
    'branchName': branchName,
    'designation': designation,
  };
}

class AuthLoginResponseDto {
  const AuthLoginResponseDto({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresInSeconds,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresInSeconds;
  final UserSummaryDto user;

  factory AuthLoginResponseDto.fromJson(Map<String, dynamic> json) {
    return AuthLoginResponseDto(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      expiresInSeconds: (json['expiresInSeconds'] as num?)?.toInt() ?? 900,
      user: UserSummaryDto.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class AcademicNodeDto {
  const AcademicNodeDto({
    required this.id,
    required this.name,
    this.code,
    this.programId,
    this.departmentId,
    this.sessionId,
    this.batchId,
  });

  final String id;
  final String name;
  final String? code;
  final String? programId;
  final String? departmentId;
  final String? sessionId;
  final String? batchId;

  String get displayLabel =>
      code != null && code!.isNotEmpty ? '$code — $name' : name;

  factory AcademicNodeDto.fromJson(Map<String, dynamic> json) {
    return AcademicNodeDto(
      id: json['id'] as String,
      name: json['name'] as String,
      code: json['code'] as String?,
      programId: (json['programId'] ?? json['program_id']) as String?,
      departmentId: (json['departmentId'] ?? json['department_id']) as String?,
      sessionId: (json['sessionId'] ?? json['session_id']) as String?,
      batchId: (json['batchId'] ?? json['batch_id']) as String?,
    );
  }
}

class AcademicCatalogDto {
  const AcademicCatalogDto({
    required this.programs,
    required this.departments,
    required this.sessions,
    required this.terms,
    required this.batches,
    required this.sections,
    this.branches = const <AcademicNodeDto>[],
    this.institutionName = 'Saic Institute of Management and Technology (SIMT)',
  });

  final List<AcademicNodeDto> programs;
  final List<AcademicNodeDto> departments;
  final List<AcademicNodeDto> sessions;
  final List<AcademicNodeDto> terms;
  final List<AcademicNodeDto> batches;
  final List<AcademicNodeDto> sections;
  final List<AcademicNodeDto> branches;
  final String institutionName;

  factory AcademicCatalogDto.fromJson(Map<String, dynamic> json) {
    List<AcademicNodeDto> parseList(String key) {
      final raw = json[key] as List<dynamic>? ?? const <dynamic>[];
      return raw
          .map((item) => AcademicNodeDto.fromJson(item as Map<String, dynamic>))
          .toList();
    }

    final inst = json['institution'] as Map<String, dynamic>?;
    final instName =
        (inst?['name'] as String?) ??
        'Saic Institute of Management and Technology (SIMT)';

    return AcademicCatalogDto(
      programs: parseList('programs'),
      departments: parseList('departments'),
      sessions: parseList('sessions'),
      terms: parseList('terms'),
      batches: parseList('batches'),
      sections: parseList('sections'),
      branches: parseList('branches'),
      institutionName: instName,
    );
  }
}

class VerificationStatusDto {
  const VerificationStatusDto({
    required this.accountStatus,
    this.studentIdNumber,
    this.verifiedStudentIdNumber,
    this.latestRequestId,
    this.latestStatus,
    this.attemptNumber,
    this.rejectionReason,
  });

  final String accountStatus;
  final String? studentIdNumber;
  final String? verifiedStudentIdNumber;
  final String? latestRequestId;
  final String? latestStatus;
  final int? attemptNumber;
  final String? rejectionReason;

  factory VerificationStatusDto.fromJson(Map<String, dynamic> json) {
    final latest = json['latestRequest'] as Map<String, dynamic>?;
    return VerificationStatusDto(
      accountStatus: json['accountStatus'] as String,
      studentIdNumber: json['studentIdNumber'] as String?,
      verifiedStudentIdNumber: json['verifiedStudentIdNumber'] as String?,
      latestRequestId: latest?['id'] as String?,
      latestStatus: latest?['status'] as String?,
      attemptNumber: (latest?['attemptNumber'] as num?)?.toInt(),
      rejectionReason:
          (latest?['rejectionReason'] ?? latest?['review_notes']) as String?,
    );
  }
}

class StudentSubjectOfferingDto {
  const StudentSubjectOfferingDto({
    required this.id,
    required this.subjectCode,
    required this.subjectName,
    required this.creditHours,
  });

  final String id;
  final String subjectCode;
  final String subjectName;
  final int creditHours;

  factory StudentSubjectOfferingDto.fromJson(Map<String, dynamic> json) {
    final subject =
        json['subject'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    return StudentSubjectOfferingDto(
      id: (json['id'] as String?) ?? '',
      subjectCode: (subject['code'] as String?) ?? '',
      subjectName: (subject['name'] as String?) ?? '',
      creditHours: (subject['creditHours'] as num?)?.toInt() ?? 0,
    );
  }
}

class StudentAcademicOverviewDto {
  const StudentAcademicOverviewDto({
    required this.studentIdNumber,
    required this.programName,
    required this.departmentName,
    required this.sessionName,
    required this.termName,
    required this.batchName,
    required this.sectionName,
    this.verifiedStudentIdNumber,
    this.subjectOfferings = const <StudentSubjectOfferingDto>[],
  });

  final String studentIdNumber;

  /// The verified (admin-confirmed) student ID, present only after verification.
  final String? verifiedStudentIdNumber;
  final String programName;
  final String departmentName;
  final String sessionName;
  final String termName;
  final String batchName;
  final String sectionName;
  final List<StudentSubjectOfferingDto> subjectOfferings;

  /// Parses the flat `GET /students/me/academic` response.
  ///
  /// The backend returns a raw studentProfile Prisma select:
  /// `{ studentIdNumber, verifiedStudentIdNumber, program:{name,...},
  ///    department:{name,...}, session:{name,...}, term:{name,...},
  ///    batch:{name,...}, section:{name,..., subjectOfferings:[...]} }`
  /// There is no wrapping `academic` key and no `accountStatus` field.
  /// The caller should use `AuthState.user.accountStatus` for account status.
  factory StudentAcademicOverviewDto.fromJson(Map<String, dynamic> json) {
    String readField(String nestedKey, List<String> flatKeys) {
      final node = json[nestedKey];
      if (node is Map<String, dynamic>) {
        final name = node['name'] as String?;
        if (name != null && name.isNotEmpty) return name;
        final code = node['code'] as String?;
        if (code != null && code.isNotEmpty) return code;
      }
      for (final fk in flatKeys) {
        final val = json[fk] as String?;
        if (val != null && val.isNotEmpty) return val;
      }
      return '';
    }

    final sectionNode = json['section'] as Map<String, dynamic>?;
    final rawOfferings =
        (sectionNode?['subjectOfferings'] ?? json['subjectOfferings'])
            as List<dynamic>? ??
        const <dynamic>[];

    return StudentAcademicOverviewDto(
      studentIdNumber:
          (json['studentIdNumber'] ?? json['student_id_number'] ?? '')
              as String,
      verifiedStudentIdNumber:
          (json['verifiedStudentIdNumber'] ??
                  json['verified_student_id_number'])
              as String?,
      programName: readField('program', const ['program_name', 'program_code']),
      departmentName: readField('department', const [
        'department_name',
        'department_code',
      ]),
      sessionName: readField('session', const ['session_name', 'session_code']),
      termName: readField('term', const ['term_name', 'current_term_name']),
      batchName: readField('batch', const ['batch_name', 'batch_code']),
      sectionName: readField('section', const ['section_name', 'section_code']),
      subjectOfferings: rawOfferings
          .whereType<Map<String, dynamic>>()
          .map(StudentSubjectOfferingDto.fromJson)
          .toList(),
    );
  }
}

class TeacherAssignmentItemDto {
  const TeacherAssignmentItemDto({
    required this.id,
    required this.sectionId,
    required this.sectionName,
    required this.subjectCode,
    required this.subjectName,
    required this.termName,
    this.sectionCode = '',
    this.batchName = '',
  });

  final String id;
  final String sectionId;
  final String sectionName;
  final String sectionCode;
  final String batchName;
  final String subjectCode;
  final String subjectName;
  final String termName;

  factory TeacherAssignmentItemDto.fromJson(Map<String, dynamic> json) {
    final section =
        json['section'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final batch =
        section['batch'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final subject =
        json['subject'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final term =
        json['term'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    return TeacherAssignmentItemDto(
      id: (json['subject_offering_id'] ?? json['id'] ?? '') as String,
      sectionId: (section['id'] ?? json['section_id'] ?? '') as String,
      sectionName: (section['name'] ?? json['section_name'] ?? '') as String,
      sectionCode: (section['code'] ?? json['section_code'] ?? '') as String,
      batchName:
          (batch['name'] ??
                  batch['code'] ??
                  json['batch_name'] ??
                  json['batch_code'] ??
                  '')
              as String,
      subjectCode: (subject['code'] ?? json['subject_code'] ?? '') as String,
      subjectName: (subject['name'] ?? json['subject_name'] ?? '') as String,
      termName: (term['name'] ?? json['term_name'] ?? '') as String,
    );
  }
}

class TeacherAssignmentsResponseDto {
  const TeacherAssignmentsResponseDto({
    required this.designation,
    required this.departmentName,
    required this.assignments,
  });

  final String designation;
  final String departmentName;
  final List<TeacherAssignmentItemDto> assignments;

  factory TeacherAssignmentsResponseDto.fromJson(Map<String, dynamic> json) {
    final profile =
        json['teacherProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final dept =
        profile['department'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final rawAssignments =
        (json['assignments'] ?? json['items']) as List<dynamic>? ??
        const <dynamic>[];
    return TeacherAssignmentsResponseDto(
      designation: (profile['designation'] as String?) ?? '',
      departmentName: (dept['name'] as String?) ?? '',
      assignments: rawAssignments
          .map(
            (item) =>
                TeacherAssignmentItemDto.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
    );
  }
}
