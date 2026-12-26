import 'package:equatable/equatable.dart';

class BoardCurriculumDto extends Equatable {
  const BoardCurriculumDto({
    required this.id,
    required this.label,
    required this.defaultRegulation,
  });

  final String id;
  final String label;
  final String defaultRegulation;

  factory BoardCurriculumDto.fromJson(Map<String, dynamic> json) {
    return BoardCurriculumDto(
      id: (json['id'] ?? '').toString().trim(),
      label: (json['label'] ?? json['id'] ?? '').toString().trim(),
      defaultRegulation: (json['defaultRegulation'] ?? '2022').toString().trim(),
    );
  }

  @override
  List<Object?> get props => [id, label, defaultRegulation];
}

class BoardInstituteDto extends Equatable {
  const BoardInstituteDto({this.name, this.code});

  final String? name;
  final String? code;

  factory BoardInstituteDto.fromDynamic(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final name = _cleanString(raw['name']);
      final code = _cleanString(raw['code']);
      return BoardInstituteDto(name: name, code: code);
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return BoardInstituteDto(name: raw.trim());
    }
    return const BoardInstituteDto();
  }

  bool get hasInfo => (name != null && name!.isNotEmpty) || (code != null && code!.isNotEmpty);

  @override
  List<Object?> get props => [name, code];
}

class BoardFailedSubjectDto extends Equatable {
  const BoardFailedSubjectDto({
    this.subCode,
    this.subName,
    this.originSemester,
    this.type,
  });

  final String? subCode;
  final String? subName;
  final String? originSemester;
  final String? type;

  factory BoardFailedSubjectDto.fromDynamic(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      return BoardFailedSubjectDto(
        subCode: _cleanString(raw['subCode']),
        subName: _cleanString(raw['subName']),
        originSemester: _cleanString(raw['originSemester']),
        type: _cleanString(raw['type']),
      );
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return BoardFailedSubjectDto(subCode: raw.trim());
    }
    return const BoardFailedSubjectDto();
  }

  @override
  List<Object?> get props => [subCode, subName, originSemester, type];
}

class BoardSemesterAttemptDto extends Equatable {
  const BoardSemesterAttemptDto({
    this.gpa,
    this.date,
    this.promotionType,
    this.failedSubjects = const <BoardFailedSubjectDto>[],
  });

  final String? gpa;
  final String? date;
  final String? promotionType;
  final List<BoardFailedSubjectDto> failedSubjects;

  factory BoardSemesterAttemptDto.fromJson(Map<String, dynamic> json) {
    final rawFailed = json['failedSubjects'] as List<dynamic>? ?? const <dynamic>[];
    final gpaVal = json['gpa'];
    return BoardSemesterAttemptDto(
      gpa: gpaVal != null && gpaVal.toString().trim().isNotEmpty
          ? gpaVal.toString().trim()
          : null,
      date: _cleanString(json['date']),
      promotionType: _cleanString(json['promotionType']),
      failedSubjects: rawFailed
          .map(BoardFailedSubjectDto.fromDynamic)
          .where((f) => f.subCode != null || f.subName != null)
          .toList(),
    );
  }

  @override
  List<Object?> get props => [gpa, date, promotionType, failedSubjects];
}

class BoardSemesterResultDto extends Equatable {
  const BoardSemesterResultDto({
    required this.semester,
    this.status,
    this.gpa,
    this.results = const <BoardSemesterAttemptDto>[],
  });

  final String semester;
  final String? status;
  final String? gpa;
  final List<BoardSemesterAttemptDto> results;

  factory BoardSemesterResultDto.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'] as List<dynamic>? ?? const <dynamic>[];
    final attempts = rawResults
        .whereType<Map<String, dynamic>>()
        .map(BoardSemesterAttemptDto.fromJson)
        .toList();

    final semVal = json['semester'];
    final gpaVal = json['gpa'];

    return BoardSemesterResultDto(
      semester: semVal != null && semVal.toString().trim().isNotEmpty
          ? semVal.toString().trim()
          : '—',
      status: _cleanString(json['status']),
      gpa: gpaVal != null && gpaVal.toString().trim().isNotEmpty
          ? gpaVal.toString().trim()
          : null,
      results: attempts,
    );
  }

  BoardSemesterAttemptDto? get latestAttempt =>
      results.isNotEmpty ? results.first : null;

  String? get displayGpa => latestAttempt?.gpa ?? gpa;

  String? get displayDate {
    final raw = latestAttempt?.date;
    if (raw == null || raw.isEmpty) return null;
    return raw.length >= 10 ? raw.substring(0, 10) : raw;
  }

  String? get promotionType => latestAttempt?.promotionType;

  List<BoardFailedSubjectDto> get failedSubjects =>
      latestAttempt?.failedSubjects ?? const <BoardFailedSubjectDto>[];

  bool get isPassed {
    final s = (status ?? '').toUpperCase();
    if (s.contains('PASS')) return true;
    if (s.contains('FAIL') || s.contains('REFER')) return false;
    return failedSubjects.isEmpty && displayGpa != null;
  }

  bool get isReferred {
    final s = (status ?? '').toUpperCase();
    if (s.contains('REFER') || s.contains('FAIL')) return true;
    return failedSubjects.isNotEmpty;
  }

  @override
  List<Object?> get props => [semester, status, gpa, results];
}

class BoardResultDto extends Equatable {
  const BoardResultDto({
    required this.roll,
    required this.curriculumId,
    required this.regulation,
    this.deptCode,
    this.institute,
    this.semesterResults = const <BoardSemesterResultDto>[],
    this.currentFailedSubjects = const <BoardFailedSubjectDto>[],
    this.sourceUrl,
    this.cached = false,
    this.updated = false,
    this.stale = false,
    this.lastFetchedAt,
    this.lastChangedAt,
    this.refreshError,
  });

  final String roll;
  final String curriculumId;
  final String regulation;
  final String? deptCode;
  final BoardInstituteDto? institute;
  final List<BoardSemesterResultDto> semesterResults;
  final List<BoardFailedSubjectDto> currentFailedSubjects;
  final String? sourceUrl;
  final bool cached;
  final bool updated;
  final bool stale;
  final DateTime? lastFetchedAt;
  final DateTime? lastChangedAt;
  final String? refreshError;

  factory BoardResultDto.fromJson(Map<String, dynamic> json) {
    final rawSemesters =
        json['semesterResults'] as List<dynamic>? ?? const <dynamic>[];
    final rawFailed =
        json['currentFailedSubjects'] as List<dynamic>? ?? const <dynamic>[];

    final institute = json['institute'] != null
        ? BoardInstituteDto.fromDynamic(json['institute'])
        : null;

    return BoardResultDto(
      roll: (json['roll'] ?? '').toString().trim(),
      curriculumId: BoardCurriculumCatalog.normalize(
        (json['curriculumId'] ?? 'diploma_in_engineering').toString(),
      ),
      regulation: (json['regulation'] ?? '2022').toString().trim(),
      deptCode: _cleanString(json['deptCode']),
      institute: (institute != null && institute.hasInfo) ? institute : null,
      semesterResults: rawSemesters
          .whereType<Map<String, dynamic>>()
          .map(BoardSemesterResultDto.fromJson)
          .toList(),
      currentFailedSubjects: rawFailed
          .map(BoardFailedSubjectDto.fromDynamic)
          .where((f) => f.subCode != null || f.subName != null)
          .toList(),
      sourceUrl: _cleanString(json['sourceUrl']),
      cached: json['cached'] == true,
      updated: json['updated'] == true,
      stale: json['stale'] == true,
      lastFetchedAt: _parseDateTime(json['lastFetchedAt']),
      lastChangedAt: _parseDateTime(json['lastChangedAt']),
      refreshError: _cleanString(json['refreshError']),
    );
  }

  @override
  List<Object?> get props => [
    roll,
    curriculumId,
    regulation,
    deptCode,
    institute,
    semesterResults,
    currentFailedSubjects,
    sourceUrl,
    cached,
    updated,
    stale,
    lastFetchedAt,
    lastChangedAt,
    refreshError,
  ];
}

abstract final class BoardCurriculumCatalog {
  static const List<String> supportedRegulations = <String>[
    '2022',
    '2016',
    '2010',
    '0',
  ];

  static const Map<String, String> _legacyAliases = <String, String>{
    'diploma_in_textile': 'diploma_in_textile_engineering',
  };

  /// Fallback mirror of `/api/v1/board-results/exams` used before/if the
  /// dynamic curriculum list loads.
  static const List<BoardCurriculumDto> fallbackCurriculums = <BoardCurriculumDto>[
    BoardCurriculumDto(id: 'diploma_in_engineering', label: 'Diploma in Engineering', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'ssc_vocational', label: 'SSC (Vocational)', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'dakhil_vocational', label: 'Dakhil (Vocational)', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_engineering_army', label: 'Diploma in Engineering (Army)', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_engineering_naval', label: 'Diploma in Engineering (Naval)', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_textile_engineering', label: 'Diploma in Textile Engineering', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_tourism_and_hospitality', label: 'Diploma in Tourism And Hospitality', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_agriculture', label: 'Diploma in Agriculture', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_fisheries', label: 'Diploma in Fisheries', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_forestry', label: 'Diploma in Forestry', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'diploma_in_livestock', label: 'Diploma in Livestock', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'certificate_in_marine_trade', label: 'Certificate In Marine Trade', defaultRegulation: '0'),
    BoardCurriculumDto(id: 'diploma_in_medical_technology', label: 'Diploma in Medical Technology', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'hsc_bm', label: 'HSC (BMT)', defaultRegulation: '0'),
    BoardCurriculumDto(id: 'hsc_vocational', label: 'HSC (Vocational)', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'advanced_certificate_course', label: 'Advanced Certificate Course', defaultRegulation: '0'),
    BoardCurriculumDto(id: 'national_skill_standard_basic_certificate_course', label: 'National Skill Standard Basic Certificate Course', defaultRegulation: '0'),
    BoardCurriculumDto(id: 'one_year_certificate_course', label: 'One Year Certificate Course', defaultRegulation: '0'),
    BoardCurriculumDto(id: 'diploma_in_commerce', label: 'Diploma in Commerce', defaultRegulation: '2022'),
    BoardCurriculumDto(id: 'certificate_in_medical_ultrasound', label: 'Certificate In Medical Ultrasound', defaultRegulation: '0'),
  ];

  static String normalize(String raw) {
    final trimmed = raw.trim().toLowerCase();
    if (trimmed.isEmpty) return 'diploma_in_engineering';
    return _legacyAliases[trimmed] ?? trimmed;
  }

  static String inferFromDepartment(String? hint) {
    final lower = (hint ?? '').toLowerCase();
    if (lower.contains('textile')) {
      return 'diploma_in_textile_engineering';
    }
    if (lower.contains('medical') || lower.contains('pathology') || lower.contains('nursing')) {
      return 'diploma_in_medical_technology';
    }
    if (lower.contains('agriculture')) {
      return 'diploma_in_agriculture';
    }
    if (lower.contains('tourism') || lower.contains('hospitality')) {
      return 'diploma_in_tourism_and_hospitality';
    }
    if (lower.contains('commerce')) {
      return 'diploma_in_commerce';
    }
    return 'diploma_in_engineering';
  }

  static String labelFor(String id, List<BoardCurriculumDto> curriculums) {
    final normalized = normalize(id);
    for (final c in curriculums) {
      if (c.id == normalized) return c.label;
    }
    for (final c in fallbackCurriculums) {
      if (c.id == normalized) return c.label;
    }
    return normalized;
  }
}

String? _cleanString(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty ? null : s;
}

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}
