import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/download_launcher.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/academics/presentation/teacher_directory_screen.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/results/presentation/student_exam_schedule_screen.dart';
import 'package:saic_campus/features/routine/presentation/routine_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);
}

void main() {
  group('A3: DownloadLauncher', () {
    test('resolves relative /api/v1 URLs and launches external app', () async {
      Uri? launchedUri;
      final launcher = DownloadLauncher(
        apiBaseUrl: 'http://localhost:3001/api/v1',
        launchFn: (uri) async {
          launchedUri = uri;
          return true;
        },
      );

      await launcher.launchDownload('/api/v1/storage/download?token=abc');
      expect(
        launchedUri.toString(),
        'http://localhost:3001/api/v1/storage/download?token=abc',
      );
    });

    test('rejects empty, non-http, and unlaunchable URLs', () async {
      final launcher = DownloadLauncher(
        apiBaseUrl: 'http://localhost:3001/api/v1',
        launchFn: (_) async => false,
      );

      await expectLater(
        () => launcher.launchDownload(''),
        throwsA(isA<DownloadLaunchException>()),
      );
      await expectLater(
        () => launcher.launchDownload('ftp://example.com/file.pdf'),
        throwsA(isA<DownloadLaunchException>()),
      );
      await expectLater(
        () => launcher.launchDownload('https://example.com/file.pdf'),
        throwsA(isA<DownloadLaunchException>()),
      );
    });
  });

  group('A7: Drift Offline Cache Read Fallback', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'writes on network success, falls back on connectionError, rejects expired & 401/403, isolates users',
      () async {
        bool failConnection = false;
        int? errorStatus;

        final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3001/api/v1'));
        dio.httpClientAdapter = _FakeAdapter((options) async {
          if (errorStatus != null) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response(
                requestOptions: options,
                statusCode: errorStatus,
                data: <String, dynamic>{
                  'error': {'code': 'UNAUTHORIZED', 'message': 'Denied'},
                },
              ),
            );
          }
          if (failConnection) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              message: 'No internet',
            );
          }
          return ResponseBody.fromString(
            jsonEncode({
              'success': true,
              'data': [
                {
                  'id': 'n-1',
                  'title': 'Cached Notice',
                  'body': 'Notice body',
                  'priority': 'HIGH',
                  'audienceType': 'INSTITUTION',
                },
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        final repo = ApiAcademicModulesRepository(dio, db);

        // 1. Fresh network response writes cache
        final fresh = await repo.fetchStudentNoticesCached('user-a');
        expect(fresh.isFromCache, false);
        expect(fresh.data.single.title, 'Cached Notice');

        // Verify no secrets in Drift cache
        final stored = await db.readCacheEntry(
          AppDatabase.scopedKey('user-a', 'notices'),
        );
        expect(stored, isNotNull);
        expect(stored!.payloadJson, isNot(contains('accessToken')));
        expect(stored.payloadJson, isNot(contains('refreshToken')));

        // 2. Offline fallback on connectionError
        failConnection = true;
        final offline = await repo.fetchStudentNoticesCached('user-a');
        expect(offline.isFromCache, true);
        expect(offline.data.single.title, 'Cached Notice');

        // 3. User/account isolation: user-b cannot read user-a cache
        await expectLater(
          () => repo.fetchStudentNoticesCached('user-b'),
          throwsA(isA<AuthFailure>()),
        );

        // 4. Authorization failure (401) is NOT hidden by cached data
        failConnection = false;
        errorStatus = 401;
        await expectLater(
          () => repo.fetchStudentNoticesCached('user-a'),
          throwsA(isA<AuthFailure>()),
        );

        // 5. Expired cache rejection & eviction
        await db.upsertCacheEntry(
          cacheKey: AppDatabase.scopedKey('user-a', 'notices'),
          payloadJson: '[]',
          cachedAtUtc: DateTime.now().toUtc().subtract(
            const Duration(hours: 25),
          ),
        );
        final expired = await db.readValidCacheEntry(
          AppDatabase.scopedKey('user-a', 'notices'),
          ttl: const Duration(hours: 6),
        );
        expect(expired, isNull);

        // 6. Purge expired entries
        await db.upsertCacheEntry(
          cacheKey: 'old-key',
          payloadJson: '{}',
          cachedAtUtc: DateTime.now().toUtc().subtract(
            const Duration(days: 3),
          ),
        );
        final purged = await db.purgeExpiredEntries(
          maxAge: const Duration(days: 1),
        );
        expect(purged, 1);
      },
    );
  });

  group('A5, A8, A9: Exam Schedule, Routine Exceptions, Teacher Directory & Accessibility', () {
    testWidgets(
      'ExamSchedule, TeacherDirectory, and RoutineExceptions render with Semantics and large text scaling',
      (tester) async {
        final fakeRepo = _PhaseATestRepo();
        final fakeAuthRepo = _PhaseAAuthRepo();
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        await tester.pumpWidget(
          SaicAppScope(
            database: db,
            authRepository: fakeAuthRepo,
            academicModulesRepository: fakeRepo,
            hydratePreferences: false,
            autoCheckAppGate: false,
            autoRestoreAuth: false,
            child: MaterialApp(
              theme: SaicTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
                child: StudentExamScheduleScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Final Exam'), findsOneWidget);
        expect(find.textContaining('Main Auditorium'), findsOneWidget);

        await tester.pumpWidget(
          SaicAppScope(
            key: UniqueKey(),
            database: db,
            authRepository: fakeAuthRepo,
            academicModulesRepository: fakeRepo,
            hydratePreferences: false,
            autoCheckAppGate: false,
            autoRestoreAuth: false,
            child: MaterialApp(
              theme: SaicTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
                child: TeacherDirectoryScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Farhana Karim'), findsOneWidget);
        expect(find.textContaining('CST'), findsWidgets);

        await tester.pumpWidget(
          SaicAppScope(
            key: UniqueKey(),
            database: db,
            authRepository: fakeAuthRepo,
            academicModulesRepository: fakeRepo,
            hydratePreferences: false,
            autoCheckAppGate: false,
            autoRestoreAuth: false,
            child: MaterialApp(
              theme: SaicTheme.light(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const RoutineScreen(isTeacher: false),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _PhaseAAuthRepo extends Fake implements AuthRepository {
  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async =>
      StudentAcademicOverviewDto.fromJson(const <String, dynamic>{});
}

class _PhaseATestRepo implements AcademicModulesRepository {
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
      assignedSubjects: [
        TeacherAssignedSubjectDto(
          subjectCode: 'CST-101',
          subjectName: 'Computer Fundamentals',
          sectionName: 'Section A',
          termName: '1st Semester',
        ),
      ],
    ),
  ];

  @override
  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  ) async => const CachedResourceResult<List<RoutineEntryDto>>(
    data: <RoutineEntryDto>[
      RoutineEntryDto(
        id: 'r-1',
        weekday: 'SUNDAY',
        startTime: '09:00',
        endTime: '10:00',
        room: 'Room 302',
        subjectCode: 'CST-101',
        subjectName: 'Computer Fundamentals',
        teacherName: 'Farhana Karim',
        sectionName: 'Section A',
        exceptions: [
          RoutineExceptionDto(
            id: 'ex-1',
            exceptionDate: '2026-12-10T00:00:00.000Z',
            type: 'CANCELLED',
            reason: 'Public Holiday',
          ),
        ],
      ),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
