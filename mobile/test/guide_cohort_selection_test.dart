import 'package:flutter_test/flutter_test.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/features/teacher/presentation/guide_cohort_selection.dart';

void main() {
  const catalog = AcademicCatalogDto(
    programs: [
      AcademicNodeDto(id: 'p1', name: 'Program 1'),
      AcademicNodeDto(id: 'p2', name: 'Program 2'),
    ],
    departments: [
      AcademicNodeDto(id: 'd1', name: 'Department 1', programId: 'p1'),
      AcademicNodeDto(id: 'd2', name: 'Department 2', programId: 'p2'),
    ],
    sessions: [
      AcademicNodeDto(id: 's1', name: 'Session 1', programId: 'p1'),
      AcademicNodeDto(id: 's2', name: 'Session 2', programId: 'p1'),
      AcademicNodeDto(id: 's3', name: 'Session 3', programId: 'p2'),
    ],
    terms: [
      AcademicNodeDto(id: 't1', name: 'Term 1', sessionId: 's1'),
      AcademicNodeDto(id: 't2', name: 'Term 2', sessionId: 's2'),
      AcademicNodeDto(id: 't3', name: 'Term 3', sessionId: 's3'),
    ],
    batches: [
      AcademicNodeDto(
        id: 'b1',
        name: 'Batch 1',
        departmentId: 'd1',
        sessionId: 's1',
      ),
      AcademicNodeDto(
        id: 'b2',
        name: 'Batch 2',
        departmentId: 'd1',
        sessionId: 's2',
      ),
      AcademicNodeDto(
        id: 'b3',
        name: 'Batch 3',
        departmentId: 'd2',
        sessionId: 's3',
      ),
    ],
    sections: [
      AcademicNodeDto(id: 'c1', name: 'Section 1', batchId: 'b1'),
      AcademicNodeDto(id: 'c2', name: 'Section 2', batchId: 'b2'),
      AcademicNodeDto(id: 'c3', name: 'Section 3', batchId: 'b3'),
    ],
  );

  test('parent changes replace dependent cohort selections', () {
    final selection = GuideCohortSelection(catalog);
    expect(selection.isComplete, isTrue);
    expect(selection.sectionId, 'c1');
    selection.selectSession('s2');
    expect(selection.termId, 't2');
    expect(selection.batchId, 'b2');
    expect(selection.sectionId, 'c2');
    selection.selectProgram('p2');
    expect(selection.departmentId, 'd2');
    expect(selection.sessionId, 's3');
    expect(selection.termId, 't3');
    expect(selection.batchId, 'b3');
    expect(selection.sectionId, 'c3');
    expect(selection.isComplete, isTrue);
    selection.selectSection('c1');
    expect(selection.isComplete, isFalse);
  });

  test('missing dependent data clears stale selections', () {
    final selection = GuideCohortSelection(catalog)..selectDepartment(null);
    expect(selection.batches, isEmpty);
    expect(selection.sectionId, isNull);
    expect(selection.isComplete, isFalse);
  });
}
