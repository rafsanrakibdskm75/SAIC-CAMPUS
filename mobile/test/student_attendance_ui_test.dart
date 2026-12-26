import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/attendance/presentation/student_attendance_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _FakeAttendanceRepo extends Fake implements AcademicModulesRepository {
  @override
  Future<CachedResourceResult<StudentAttendanceSummaryDto>>
  fetchStudentAttendanceCached(String userId) async {
    return const CachedResourceResult(
      isFromCache: true,
      data: StudentAttendanceSummaryDto(
        totalSessions: 1,
        attendedSessions: 1,
        percentage: 100,
        subjects: [],
        recentRecords: [
          {
            'subject_code': 'C101',
            'subject_name': 'Computing',
            'session_date': '2026-12-01',
            'status': 'PRESENT',
          },
        ],
      ),
    );
  }
}

void main() {
  testWidgets('Cached attendance shows dated records at large text scale', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      SaicAppScope(
        database: db,
        academicModulesRepository: _FakeAttendanceRepo(),
        hydratePreferences: false,
        autoCheckAppGate: false,
        autoRestoreAuth: false,
        child: MaterialApp(
          theme: ThemeData.dark(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const StudentAttendanceScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Showing offline cached data'), findsOneWidget);
    expect(find.textContaining('C101 — Computing'), findsOneWidget);
    expect(find.text('2026-12-01'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
