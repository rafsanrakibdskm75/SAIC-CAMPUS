class RoutineExceptionDto {
  const RoutineExceptionDto({
    required this.id,
    required this.exceptionDate,
    required this.type,
    this.reason,
    this.overrideStartTime,
    this.overrideEndTime,
    this.overrideRoom,
  });

  final String id;
  final String exceptionDate;
  final String type;
  final String? reason;
  final String? overrideStartTime;
  final String? overrideEndTime;
  final String? overrideRoom;

  factory RoutineExceptionDto.fromJson(Map<String, dynamic> json) {
    return RoutineExceptionDto(
      id: (json['id'] as String?) ?? '',
      exceptionDate: (json['exceptionDate'] as String?) ?? '',
      type: (json['type'] as String?) ?? 'CANCELLED',
      reason: json['reason'] as String?,
      overrideStartTime: json['overrideStartTime'] as String?,
      overrideEndTime: json['overrideEndTime'] as String?,
      overrideRoom: json['overrideRoom'] as String?,
    );
  }
}

class RoutineEntryDto {
  const RoutineEntryDto({
    required this.id,
    required this.weekday,
    required this.startTime,
    required this.endTime,
    required this.room,
    required this.subjectCode,
    required this.subjectName,
    required this.teacherName,
    required this.sectionName,
    this.exceptions = const <RoutineExceptionDto>[],
  });

  final String id;
  final String weekday;
  final String startTime;
  final String endTime;
  final String room;
  final String subjectCode;
  final String subjectName;
  final String teacherName;
  final String sectionName;
  final List<RoutineExceptionDto> exceptions;

  factory RoutineEntryDto.fromJson(Map<String, dynamic> json) {
    final subject =
        json['subject'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final section =
        json['section'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final teacher =
        json['teacherProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final teacherUser =
        teacher['user'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final rawExceptions =
        json['exceptions'] as List<dynamic>? ?? const <dynamic>[];
    return RoutineEntryDto(
      id: (json['id'] as String?) ?? '',
      weekday: (json['weekday'] as String?) ?? '',
      startTime: (json['startTime'] ?? json['start_time'] ?? '') as String,
      endTime: (json['endTime'] ?? json['end_time'] ?? '') as String,
      room: (json['room'] ?? json['room_label'] ?? '') as String,
      subjectCode: (subject['code'] ?? json['subject_code'] ?? '') as String,
      subjectName: (subject['name'] ?? json['subject_name'] ?? '') as String,
      teacherName:
          (teacherUser['fullName'] ?? json['teacher_name'] ?? '') as String,
      sectionName:
          (section['name'] ?? json['section_name'] ?? json['section_code'] ?? '')
              as String,
      exceptions: rawExceptions
          .whereType<Map<String, dynamic>>()
          .map(RoutineExceptionDto.fromJson)
          .toList(),
    );
  }
}

class StudentSubjectAttendanceDto {
  const StudentSubjectAttendanceDto({
    required this.subjectOfferingId,
    required this.subjectCode,
    required this.subjectName,
    required this.total,
    required this.present,
    required this.late,
    required this.absent,
    required this.excused,
    required this.percentage,
  });

  final String subjectOfferingId;
  final String subjectCode;
  final String subjectName;
  final int total;
  final int present;
  final int late;
  final int absent;
  final int excused;
  final int percentage;

  factory StudentSubjectAttendanceDto.fromJson(Map<String, dynamic> json) {
    return StudentSubjectAttendanceDto(
      subjectOfferingId: (json['subjectOfferingId'] as String?) ?? '',
      subjectCode: (json['subjectCode'] as String?) ?? '',
      subjectName: (json['subjectName'] as String?) ?? '',
      total: (json['total'] as num?)?.toInt() ?? 0,
      present: (json['present'] as num?)?.toInt() ?? 0,
      late: (json['late'] as num?)?.toInt() ?? 0,
      absent: (json['absent'] as num?)?.toInt() ?? 0,
      excused: (json['excused'] as num?)?.toInt() ?? 0,
      percentage: (json['percentage'] as num?)?.toInt() ?? 0,
    );
  }
}

class StudentAttendanceSummaryDto {
  const StudentAttendanceSummaryDto({
    required this.totalSessions,
    required this.attendedSessions,
    required this.percentage,
    required this.subjects,
    required this.recentRecords,
  });

  final int totalSessions;
  final int attendedSessions;
  final int percentage;
  final List<StudentSubjectAttendanceDto> subjects;
  final List<Map<String, dynamic>> recentRecords;

  factory StudentAttendanceSummaryDto.fromJson(Map<String, dynamic> json) {
    final overall = json['overall'] as Map<String, dynamic>?;
    final rawSubjects = json['subjects'] as List<dynamic>?;
    final rawRecent =
        (json['recentRecords'] ?? json['records']) as List<dynamic>? ??
        const <dynamic>[];
    final recentList = rawRecent.whereType<Map<String, dynamic>>().toList();

    if (overall != null || rawSubjects != null) {
      return StudentAttendanceSummaryDto(
        totalSessions: (overall?['totalSessions'] as num?)?.toInt() ?? 0,
        attendedSessions: (overall?['attendedSessions'] as num?)?.toInt() ?? 0,
        percentage: (overall?['percentage'] as num?)?.toInt() ?? 0,
        subjects: (rawSubjects ?? const <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(StudentSubjectAttendanceDto.fromJson)
            .toList(),
        recentRecords: recentList,
      );
    }

    // Compute overall & per-subject summary from flat MySQL `records` array
    final bySubject = <String, Map<String, dynamic>>{};
    var total = 0;
    var attended = 0;
    for (final rec in recentList) {
      total++;
      final status = ((rec['status'] as String?) ?? '').toUpperCase();
      final isAttended = status == 'PRESENT' || status == 'LATE';
      if (isAttended) attended++;
      final code = (rec['subject_code'] ?? rec['subjectCode'] ?? '') as String;
      final name = (rec['subject_name'] ?? rec['subjectName'] ?? code) as String;
      final bucket = bySubject.putIfAbsent(
        code,
        () => <String, dynamic>{
          'subjectOfferingId':
              (rec['subject_offering_id'] ?? rec['subjectOfferingId'] ?? code)
                  as String,
          'subjectCode': code,
          'subjectName': name,
          'total': 0,
          'present': 0,
          'late': 0,
          'absent': 0,
          'excused': 0,
        },
      );
      bucket['total'] = (bucket['total'] as int) + 1;
      if (status == 'PRESENT') bucket['present'] = (bucket['present'] as int) + 1;
      if (status == 'LATE') bucket['late'] = (bucket['late'] as int) + 1;
      if (status == 'ABSENT') bucket['absent'] = (bucket['absent'] as int) + 1;
      if (status == 'EXCUSED') bucket['excused'] = (bucket['excused'] as int) + 1;
    }

    final subjects = bySubject.values.map((b) {
      final t = b['total'] as int;
      final att = (b['present'] as int) + (b['late'] as int);
      final pct = t > 0 ? ((att * 100) / t).round() : 0;
      return StudentSubjectAttendanceDto(
        subjectOfferingId: b['subjectOfferingId'] as String,
        subjectCode: b['subjectCode'] as String,
        subjectName: b['subjectName'] as String,
        total: t,
        present: b['present'] as int,
        late: b['late'] as int,
        absent: b['absent'] as int,
        excused: b['excused'] as int,
        percentage: pct,
      );
    }).toList();

    return StudentAttendanceSummaryDto(
      totalSessions: total,
      attendedSessions: attended,
      percentage: total > 0 ? ((attended * 100) / total).round() : 0,
      subjects: subjects,
      recentRecords: recentList,
    );
  }
}

class NoticeDto {
  const NoticeDto({
    required this.id,
    required this.title,
    required this.body,
    required this.priority,
    required this.audienceType,
    this.publishedAtUtc,
    this.attachmentFilename,
    this.attachmentMimeType,
    this.attachmentSizeBytes,
  });

  final String id;
  final String title;
  final String body;
  final String priority;
  final String audienceType;
  final String? publishedAtUtc;
  final String? attachmentFilename;
  final String? attachmentMimeType;
  final int? attachmentSizeBytes;

  factory NoticeDto.fromJson(Map<String, dynamic> json) {
    return NoticeDto(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      priority: (json['priority'] as String?) ?? 'NORMAL',
      audienceType:
          (json['audienceType'] ?? json['audience_type'] ?? 'INSTITUTION')
              as String,
      publishedAtUtc:
          (json['publishedAtUtc'] ?? json['published_at'] ?? json['created_at'])
              as String?,
      attachmentFilename:
          (json['attachmentFilename'] ?? json['attachment_name']) as String?,
      attachmentMimeType: json['attachmentMimeType'] as String?,
      attachmentSizeBytes: (json['attachmentSizeBytes'] as num?)?.toInt(),
    );
  }
}

class StudyMaterialDto {
  const StudyMaterialDto({
    required this.id,
    required this.subjectOfferingId,
    required this.title,
    required this.originalFilename,
    required this.mimeType,
    required this.sizeBytes,
    required this.subjectCode,
    required this.subjectName,
    this.status = 'PUBLISHED',
    this.description,
  });

  final String id;
  final String subjectOfferingId;
  final String title;
  final String? description;
  final String originalFilename;
  final String mimeType;
  final int sizeBytes;
  final String subjectCode;
  final String subjectName;
  final String status;

  factory StudyMaterialDto.fromJson(Map<String, dynamic> json) {
    final subject =
        json['subject'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    return StudyMaterialDto(
      id: (json['id'] as String?) ?? '',
      subjectOfferingId:
          (json['subjectOfferingId'] ?? json['subject_offering_id'] ?? '')
              as String,
      title: (json['title'] as String?) ?? '',
      description: json['description'] as String?,
      originalFilename:
          (json['originalFilename'] ?? json['file_name'] ?? '') as String,
      mimeType: (json['mimeType'] as String?) ?? 'application/octet-stream',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      subjectCode: (subject['code'] ?? json['subject_code'] ?? '') as String,
      subjectName: (subject['name'] ?? json['subject_name'] ?? '') as String,
      status: (json['status'] as String?) ?? 'PUBLISHED',
    );
  }
}

class AssignmentSubmissionDto {
  const AssignmentSubmissionDto({
    required this.id,
    required this.status,
    required this.attemptCount,
    this.textContent,
    this.attachmentFilename,
    this.marksAwarded,
    this.feedback,
  });

  final String id;
  final String status;
  final int attemptCount;
  final String? textContent;
  final String? attachmentFilename;
  final num? marksAwarded;
  final String? feedback;

  factory AssignmentSubmissionDto.fromJson(Map<String, dynamic> json) {
    final rawMarks = json['marksAwarded'];
    return AssignmentSubmissionDto(
      id: (json['id'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'SUBMITTED',
      attemptCount: (json['attemptCount'] as num?)?.toInt() ?? 1,
      textContent: json['textContent'] as String?,
      attachmentFilename: json['attachmentFilename'] as String?,
      marksAwarded: rawMarks is num
          ? rawMarks
          : num.tryParse('${rawMarks ?? ''}'),
      feedback: json['feedback'] as String?,
    );
  }
}

class StudentAssignmentDto {
  const StudentAssignmentDto({
    required this.id,
    required this.title,
    required this.instructions,
    required this.dueAtUtc,
    required this.maxMarks,
    required this.allowResubmission,
    required this.subjectCode,
    required this.subjectName,
    this.mySubmission,
  });

  final String id;
  final String title;
  final String instructions;
  final String dueAtUtc;
  final num maxMarks;
  final bool allowResubmission;
  final String subjectCode;
  final String subjectName;
  final AssignmentSubmissionDto? mySubmission;

  factory StudentAssignmentDto.fromJson(Map<String, dynamic> json) {
    final offering =
        json['subjectOffering'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final subject =
        offering['subject'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final rawSub = json['mySubmission'] as Map<String, dynamic>?;
    final rawMax = json['maxMarks'] ?? json['max_marks'];
    return StudentAssignmentDto(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      instructions: (json['instructions'] as String?) ?? '',
      dueAtUtc: (json['dueAtUtc'] ?? json['due_at'] ?? '') as String,
      maxMarks: rawMax is num ? rawMax : (num.tryParse('${rawMax ?? ''}') ?? 0),
      allowResubmission: json['allowResubmission'] == true,
      subjectCode: (subject['code'] ?? json['subject_code'] ?? '') as String,
      subjectName: (subject['name'] ?? json['subject_name'] ?? '') as String,
      mySubmission: rawSub != null
          ? AssignmentSubmissionDto.fromJson(rawSub)
          : null,
    );
  }
}

class ExamComponentResultDto {
  const ExamComponentResultDto({
    required this.name,
    required this.maxMarks,
    this.marksObtained,
  });

  final String name;
  final num maxMarks;
  final num? marksObtained;

  factory ExamComponentResultDto.fromJson(Map<String, dynamic> json) {
    final rawMax = json['maxMarks'];
    final rawObt = json['marksObtained'];
    return ExamComponentResultDto(
      name: (json['name'] as String?) ?? '',
      maxMarks: rawMax is num ? rawMax : (num.tryParse('${rawMax ?? ''}') ?? 0),
      marksObtained: rawObt is num ? rawObt : num.tryParse('${rawObt ?? ''}'),
    );
  }
}

class StudentExamResultDto {
  const StudentExamResultDto({
    required this.examId,
    required this.title,
    required this.subjectCode,
    required this.subjectName,
    required this.termName,
    required this.totalMaxMarks,
    required this.gradingConfigured,
    required this.components,
    this.totalObtained,
    this.percentage,
    this.letterGrade,
    this.gradePoint,
    this.examDate,
    this.remarks,
  });

  final String examId;
  final String title;
  final String subjectCode;
  final String subjectName;
  final String termName;
  final num totalMaxMarks;
  final num? totalObtained;
  final num? percentage;
  final bool gradingConfigured;
  final String? letterGrade;
  final num? gradePoint;
  final String? examDate;
  final String? remarks;
  final List<ExamComponentResultDto> components;

  factory StudentExamResultDto.fromJson(Map<String, dynamic> json) {
    final subject =
        json['subject'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final term =
        json['term'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final rawComps = json['components'] as List<dynamic>? ?? const <dynamic>[];
    final rawMax = json['totalMaxMarks'] ?? json['max_marks'];
    final rawObt = json['totalObtained'] ?? json['marks_obtained'];
    final rawGp = json['gradePoint'] ?? json['grade_point'];
    final totalMax = rawMax is num ? rawMax : (num.tryParse('${rawMax ?? ''}') ?? 0);
    final totalObt = rawObt is num ? rawObt : num.tryParse('${rawObt ?? ''}');
    final gp = rawGp is num ? rawGp : num.tryParse('${rawGp ?? ''}');
    final letter = (json['letterGrade'] ?? json['grade_letter']) as String?;
    final rawPct = json['percentage'];
    final pct = rawPct is num
        ? rawPct
        : (num.tryParse('${rawPct ?? ''}') ??
              (totalObt != null && totalMax > 0
                  ? ((totalObt / totalMax) * 100)
                  : null));

    return StudentExamResultDto(
      examId: (json['examId'] ?? json['exam_id'] ?? '') as String,
      title: (json['title'] ?? json['exam_title'] ?? '') as String,
      subjectCode: (subject['code'] ?? json['subject_code'] ?? '') as String,
      subjectName: (subject['name'] ?? json['subject_name'] ?? '') as String,
      termName: (term['name'] ?? json['term_name'] ?? '') as String,
      totalMaxMarks: totalMax,
      totalObtained: totalObt,
      percentage: pct,
      gradingConfigured:
          json['gradingConfigured'] == true || letter != null || gp != null,
      letterGrade: letter,
      gradePoint: gp,
      examDate: (json['examDate'] ?? json['exam_date'] ?? json['examDateUtc'])
          as String?,
      remarks: json['remarks'] as String?,
      components: rawComps
          .whereType<Map<String, dynamic>>()
          .map(ExamComponentResultDto.fromJson)
          .toList(),
    );
  }
}

class StudentExamScheduleDto {
  const StudentExamScheduleDto({
    required this.id,
    required this.title,
    required this.subjectCode,
    required this.subjectName,
    required this.termName,
    required this.sectionName,
    this.examDateUtc,
    this.venue,
  });

  final String id;
  final String title;
  final String subjectCode;
  final String subjectName;
  final String termName;
  final String sectionName;
  final String? examDateUtc;
  final String? venue;

  factory StudentExamScheduleDto.fromJson(Map<String, dynamic> json) {
    final subject =
        json['subject'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final term =
        json['term'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final section =
        json['section'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    return StudentExamScheduleDto(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      subjectCode: (subject['code'] ?? json['subject_code'] ?? '') as String,
      subjectName: (subject['name'] ?? json['subject_name'] ?? '') as String,
      termName: (term['name'] ?? json['term_name'] ?? '') as String,
      sectionName:
          (section['name'] ?? json['section_name'] ?? json['section_code'] ?? '')
              as String,
      examDateUtc: (json['examDateUtc'] ?? json['exam_date']) as String?,
      venue: json['venue'] as String?,
    );
  }
}

class TeacherAssignedSubjectDto {
  const TeacherAssignedSubjectDto({
    required this.subjectCode,
    required this.subjectName,
    required this.sectionName,
    required this.termName,
  });

  final String subjectCode;
  final String subjectName;
  final String sectionName;
  final String termName;

  factory TeacherAssignedSubjectDto.fromJson(Map<String, dynamic> json) {
    final subject =
        json['subject'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final section =
        json['section'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final term =
        json['term'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    return TeacherAssignedSubjectDto(
      subjectCode: (subject['code'] as String?) ?? '',
      subjectName: (subject['name'] as String?) ?? '',
      sectionName: (section['name'] as String?) ?? '',
      termName: (term['name'] as String?) ?? '',
    );
  }
}

class TeacherDirectoryItemDto {
  const TeacherDirectoryItemDto({
    required this.id,
    required this.fullName,
    required this.designation,
    required this.departmentCode,
    required this.departmentName,
    this.qualification,
    this.assignedSubjects = const <TeacherAssignedSubjectDto>[],
  });

  final String id;
  final String fullName;
  final String designation;
  final String? qualification;
  final String departmentCode;
  final String departmentName;
  final List<TeacherAssignedSubjectDto> assignedSubjects;

  factory TeacherDirectoryItemDto.fromJson(Map<String, dynamic> json) {
    final dept =
        json['department'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final rawSubjects =
        json['assignedSubjects'] as List<dynamic>? ?? const <dynamic>[];
    return TeacherDirectoryItemDto(
      id: (json['id'] as String?) ?? '',
      fullName: (json['fullName'] ?? json['full_name'] ?? '') as String,
      designation: (json['designation'] as String?) ?? '',
      qualification: json['qualification'] as String?,
      departmentCode: (dept['code'] ?? json['department_code'] ?? '') as String,
      departmentName: (dept['name'] ?? json['department_name'] ?? '') as String,
      assignedSubjects: rawSubjects
          .whereType<Map<String, dynamic>>()
          .map(TeacherAssignedSubjectDto.fromJson)
          .toList(),
    );
  }
}

class CachedResourceResult<T> {
  const CachedResourceResult({
    required this.data,
    this.isFromCache = false,
    this.cachedAtUtc,
  });

  final T data;
  final bool isFromCache;
  final DateTime? cachedAtUtc;
}
