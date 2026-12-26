import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/results/application/student_results_cubit.dart';
import 'package:saic_campus/features/results/data/board_results_repository.dart';
import 'package:saic_campus/features/results/domain/board_result_models.dart';
import 'package:saic_campus/features/results/presentation/student_results_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _StubModulesRepository extends Fake implements AcademicModulesRepository {
  _StubModulesRepository({this.results = const <StudentExamResultDto>[]});

  final List<StudentExamResultDto> results;
  int fetchCalls = 0;

  @override
  Future<List<StudentExamResultDto>> fetchStudentResults() async {
    fetchCalls++;
    return results;
  }
}

class _FakeBoardResultsRepository implements BoardResultsRepository {
  _FakeBoardResultsRepository({this.refreshHandler});

  final Future<BoardResultDto> Function(String roll, String cur, String reg)?
  refreshHandler;

  int fetchCurriculumsCalls = 0;
  int lookupCalls = 0;
  int refreshCalls = 0;
  String? lastRoll;
  String? lastCurriculum;
  String? lastRegulation;

  @override
  Future<List<BoardCurriculumDto>> fetchCurriculums() async {
    fetchCurriculumsCalls++;
    return BoardCurriculumCatalog.fallbackCurriculums;
  }

  @override
  Future<BoardResultDto> lookupBoardResult({
    required String roll,
    required String curriculum,
    required String regulation,
  }) async {
    lookupCalls++;
    lastRoll = roll;
    lastCurriculum = curriculum;
    lastRegulation = regulation;
    return _sampleBoardResult(roll: roll, curriculum: curriculum, regulation: regulation);
  }

  @override
  Future<BoardResultDto> refreshBoardResult({
    required String roll,
    required String curriculum,
    required String regulation,
  }) async {
    refreshCalls++;
    lastRoll = roll;
    lastCurriculum = curriculum;
    lastRegulation = regulation;
    if (refreshHandler != null) {
      return refreshHandler!(roll, curriculum, regulation);
    }
    return _sampleBoardResult(
      roll: roll,
      curriculum: curriculum,
      regulation: regulation,
      cached: true,
      updated: false,
    );
  }
}

BoardResultDto _sampleBoardResult({
  String roll = '700123',
  String curriculum = 'diploma_in_engineering',
  String regulation = '2022',
  bool cached = true,
  bool updated = false,
  bool stale = false,
  String? refreshError,
  String sem1Gpa = '3.78',
}) {
  return BoardResultDto.fromJson(<String, dynamic>{
    'roll': roll,
    'curriculumId': curriculum,
    'regulation': regulation,
    'deptCode': '66',
    'institute': <String, dynamic>{
      'name': 'SAIC Institute of Management & Technology',
      'code': '50123',
    },
    'semesterResults': <Map<String, dynamic>>[
      <String, dynamic>{
        'semester': 1,
        'status': 'passed',
        'results': <Map<String, dynamic>>[
          <String, dynamic>{
            'gpa': sem1Gpa,
            'date': '2026-06-15T00:00:00.000Z',
            'promotionType': 'Regular',
            'failedSubjects': <dynamic>[],
          },
        ],
      },
      <String, dynamic>{
        'semester': 2,
        'status': 'referred',
        'results': <Map<String, dynamic>>[
          <String, dynamic>{
            'gpa': null,
            'date': '2026-12-10T00:00:00.000Z',
            'promotionType': 'Irregular',
            'failedSubjects': <Map<String, dynamic>>[
              <String, dynamic>{
                'subCode': '66621',
                'subName': 'Database Management System',
                'originSemester': '2',
                'type': 'T',
              },
            ],
          },
        ],
      },
    ],
    'currentFailedSubjects': <Map<String, dynamic>>[
      <String, dynamic>{
        'subCode': '66621',
        'subName': 'Database Management System',
        'originSemester': '2',
        'type': 'T',
      },
    ],
    'cached': cached,
    'updated': updated,
    'stale': stale,
    'lastFetchedAt': '2026-12-20T09:30:00.000Z',
    'lastChangedAt': '2026-12-15T08:00:00.000Z',
    'refreshError': refreshError,
  });
}

void main() {
  group('BoardResultDto parsing', () {
    test('parses results (not exam_results), currentFailedSubjects, institute, deptCode', () {
      final dto = _sampleBoardResult();

      expect(dto.roll, '700123');
      expect(dto.curriculumId, 'diploma_in_engineering');
      expect(dto.regulation, '2022');
      expect(dto.deptCode, '66');
      expect(dto.institute?.name, 'SAIC Institute of Management & Technology');
      expect(dto.institute?.code, '50123');
      expect(dto.semesterResults.length, 2);

      final sem1 = dto.semesterResults[0];
      expect(sem1.displayGpa, '3.78');
      expect(sem1.displayDate, '2026-06-15');
      expect(sem1.promotionType, 'Regular');
      expect(sem1.isPassed, isTrue);
      expect(sem1.isReferred, isFalse);

      final sem2 = dto.semesterResults[1];
      expect(sem2.isReferred, isTrue);
      expect(sem2.failedSubjects.single.subCode, '66621');

      expect(dto.currentFailedSubjects.length, 1);
      expect(dto.currentFailedSubjects.single.subCode, '66621');
      expect(dto.currentFailedSubjects.single.subName, 'Database Management System');
      expect(dto.currentFailedSubjects.single.originSemester, '2');
      expect(dto.currentFailedSubjects.single.type, 'T');
      expect(dto.cached, isTrue);
      expect(dto.lastFetchedAt, isNotNull);
    });

    test('normalizes legacy textile curriculum alias', () {
      expect(
        BoardCurriculumCatalog.normalize('diploma_in_textile'),
        'diploma_in_textile_engineering',
      );
      expect(
        BoardCurriculumCatalog.inferFromDepartment('Diploma in Textile'),
        'diploma_in_textile_engineering',
      );
    });
  });

  group('StudentResultsScreen & user-initiated caching policy', () {
    testWidgets(
      'opening Results screen, switching tabs, and pulling to refresh NEVER trigger upstream BTEB refresh',
      (tester) async {
        final modulesRepo = _StubModulesRepository(
          results: const [
            StudentExamResultDto(
              examId: 'ex-1',
              title: 'Midterm Exam',
              subjectCode: '66631',
              subjectName: 'Programming Essentials',
              termName: '3rd Semester',
              totalMaxMarks: 100,
              totalObtained: 86,
              percentage: 86,
              gradingConfigured: true,
              letterGrade: 'A+',
              gradePoint: 4.0,
              examDate: '2026-11-12',
              remarks: 'Excellent performance',
              components: [
                ExamComponentResultDto(
                  name: 'Written',
                  maxMarks: 60,
                  marksObtained: 52,
                ),
              ],
            ),
          ],
        );
        final boardRepo = _FakeBoardResultsRepository();
        final cubit = StudentResultsCubit(
          modulesRepository: modulesRepo,
          dio: Dio(),
          boardRepository: boardRepo,
          initialRoll: '700123',
          departmentHint: 'Computer Science',
        )..loadAll();

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: StudentResultsScreen(cubit: cubit),
          ),
        );
        await tester.pumpAndSettle();

        // Tab 1 (College Exam) shows published result details
        expect(find.text('College Exam'), findsOneWidget);
        expect(find.text('Board Exam'), findsOneWidget);
        expect(find.text('66631 — Midterm Exam'), findsOneWidget);
        expect(find.text('Marks: 86 / 100'), findsOneWidget);
        expect(find.text('86%'), findsOneWidget);
        expect(find.text('Remarks: Excellent performance'), findsOneWidget);

        // Opening screen performed normal DB lookup only, ZERO upstream refreshes
        expect(boardRepo.lookupCalls, 1);
        expect(boardRepo.refreshCalls, 0);

        // Switch to Board Exam tab -> must NOT trigger upstream refresh
        await tester.tap(find.byKey(const ValueKey('results_tab_board')));
        await tester.pumpAndSettle();

        expect(find.text('Roll: 700123'), findsOneWidget);
        expect(find.text('Saved on server'), findsOneWidget);
        expect(find.text('GPA 3.78'), findsOneWidget);
        expect(find.text('PASSED'), findsOneWidget);
        expect(find.text('REFERRED'), findsOneWidget);
        expect(
          find.textContaining('66621 — Database Management System'),
          findsOneWidget,
        );
        expect(boardRepo.refreshCalls, 0);

        // Pull-to-refresh on Board Exam tab -> reloads DB-cached data only, NEVER upstream refresh
        await cubit.reloadCachedBoardResult();
        await tester.pumpAndSettle();
        expect(boardRepo.lookupCalls, 2);
        expect(boardRepo.refreshCalls, 0);

        // Switching curriculum/regulation -> normal DB lookup only, NEVER upstream refresh
        await tester.tap(find.byKey(const ValueKey('board_reg_2016')));
        await tester.pumpAndSettle();
        expect(boardRepo.lookupCalls, 3);
        expect(boardRepo.lastRegulation, '2016');
        expect(boardRepo.refreshCalls, 0);

        // Switch back to College Exam and back to Board Exam -> still ZERO upstream refreshes
        await tester.tap(find.byKey(const ValueKey('results_tab_college')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('results_tab_board')));
        await tester.pumpAndSettle();
        expect(boardRepo.refreshCalls, 0);

        // ONLY pressing "Check for Update" triggers refreshBoardResult
        await tester.tap(find.byKey(const ValueKey('board_check_update_button')));
        await tester.pumpAndSettle();
        expect(boardRepo.refreshCalls, 1);
        expect(
          find.text('No changes found. Your saved board result is up to date.'),
          findsOneWidget,
        );

        await cubit.close();
      },
    );

    testWidgets(
      'allows manual roll search when profile roll is missing/invalid and retains cached data on refresh failure',
      (tester) async {
        final modulesRepo = _StubModulesRepository();
        final boardRepo = _FakeBoardResultsRepository(
          refreshHandler: (roll, cur, reg) async => _sampleBoardResult(
            roll: roll,
            curriculum: cur,
            regulation: reg,
            cached: true,
            updated: false,
            stale: true,
            refreshError: 'BTEB temporarily unavailable',
          ),
        );

        final cubit = StudentResultsCubit(
          modulesRepository: modulesRepo,
          dio: Dio(),
          boardRepository: boardRepo,
          initialRoll: 'SIMT-CSE-01', // non-BTEB college ID
        )..loadAll();

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: StudentResultsScreen(cubit: cubit, initialTabIndex: 1),
          ),
        );
        await tester.pumpAndSettle();

        // Roll input is visible even though profile ID is not a 6-10 digit BTEB roll
        expect(find.byKey(const ValueKey('board_roll_input')), findsOneWidget);
        expect(boardRepo.lookupCalls, 0);
        expect(boardRepo.refreshCalls, 0);

        // Enter manual roll and search
        await tester.enterText(
          find.byKey(const ValueKey('board_roll_input')),
          '654321',
        );
        await tester.tap(find.byKey(const ValueKey('board_search_button')));
        await tester.pumpAndSettle();

        expect(boardRepo.lookupCalls, 1);
        expect(boardRepo.refreshCalls, 0);
        expect(find.text('Roll: 654321'), findsOneWidget);

        // Tap Check for Update when BTEB fails -> shows error banner AND keeps cached result visible
        await tester.tap(find.byKey(const ValueKey('board_check_update_button')));
        await tester.pumpAndSettle();

        expect(boardRepo.refreshCalls, 1);
        expect(find.text('BTEB temporarily unavailable'), findsOneWidget);
        expect(find.text('Roll: 654321'), findsOneWidget);
        expect(find.text('GPA 3.78'), findsOneWidget);

        await cubit.close();
      },
    );
  });
}
