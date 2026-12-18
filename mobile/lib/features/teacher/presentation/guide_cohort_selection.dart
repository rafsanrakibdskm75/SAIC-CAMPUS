import '../../../core/network/dto/auth_dtos.dart';

/// Keeps selections consistent with the relationships supplied by the catalog.
class GuideCohortSelection {
  GuideCohortSelection(this.catalog, {GuideCohortSelection? previous}) {
    programId = _first(catalog.programs);
    sessionId = _first(sessions);
    _resetDepartment();
    if (previous == null) return;
    if (catalog.programs.any((n) => n.id == previous.programId)) {
      selectProgram(previous.programId);
    }
    if (departments.any((n) => n.id == previous.departmentId)) {
      selectDepartment(previous.departmentId);
    }
    if (sessions.any((n) => n.id == previous.sessionId)) {
      selectSession(previous.sessionId);
    }
    if (terms.any((n) => n.id == previous.termId)) selectTerm(previous.termId);
    if (batches.any((n) => n.id == previous.batchId)) {
      selectBatch(previous.batchId);
    }
    if (sections.any((n) => n.id == previous.sectionId)) {
      selectSection(previous.sectionId);
    }
  }

  final AcademicCatalogDto catalog;
  String? programId;
  String? departmentId;
  String? sessionId;
  String? termId;
  String? batchId;
  String? sectionId;

  String? _first(List<AcademicNodeDto> nodes) =>
      nodes.isEmpty ? null : nodes.first.id;

  List<AcademicNodeDto> get sessions => catalog.sessions
      .where((n) => programId != null && n.programId == programId)
      .toList();
  List<AcademicNodeDto> get departments => catalog.departments
      .where((n) => programId != null && n.programId == programId)
      .toList();
  List<AcademicNodeDto> get terms => catalog.terms
      .where((n) => sessionId != null && n.sessionId == sessionId)
      .toList();
  List<AcademicNodeDto> get batches => catalog.batches
      .where(
        (n) =>
            departmentId != null &&
            sessionId != null &&
            n.departmentId == departmentId &&
            n.sessionId == sessionId,
      )
      .toList();
  List<AcademicNodeDto> get sections => catalog.sections
      .where((n) => batchId != null && n.batchId == batchId)
      .toList();

  void selectProgram(String? id) {
    programId = id;
    sessionId = _first(sessions);
    _resetDepartment();
  }

  void selectDepartment(String? id) {
    departmentId = id;
    _resetBatch();
  }

  void selectSession(String? id) {
    sessionId = id;
    termId = _first(terms);
    _resetBatch();
  }

  void selectTerm(String? id) => termId = id;

  void selectBatch(String? id) {
    batchId = id;
    sectionId = _first(sections);
  }

  void selectSection(String? id) => sectionId = id;

  void _resetDepartment() {
    departmentId = _first(departments);
    termId = _first(terms);
    _resetBatch();
  }

  void _resetBatch() => selectBatch(_first(batches));

  bool get isComplete =>
      programId != null &&
      catalog.programs.any((n) => n.id == programId) &&
      departments.any((n) => n.id == departmentId) &&
      sessions.any((n) => n.id == sessionId) &&
      (termId == null || terms.any((n) => n.id == termId)) &&
      batches.any((n) => n.id == batchId) &&
      sections.any((n) => n.id == sectionId);
}
