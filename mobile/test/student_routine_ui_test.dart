import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/routine/presentation/routine_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _FakeRoutineModulesRepo extends Fake implements AcademicModulesRepository {
  @override
  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  ) async =>
      const CachedResourceResult<List<RoutineEntryDto>>(
        data: [],
        isFromCache: true,
      );
}

class _FakeRoutineAuthRepo extends Fake implements AuthRepository {
  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async =>
      throw Exception('Not available in test');
}

void main() {
  for (final width in [360.0, 900.0]) {
    testWidgets('Routine supports Bangla dark mode at ${width}px and 200%', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await tester.pumpWidget(
        SaicAppScope(
          database: db,
          authRepository: _FakeRoutineAuthRepo(),
          academicModulesRepository: _FakeRoutineModulesRepo(),
          hydratePreferences: false,
          autoCheckAppGate: false,
          autoRestoreAuth: false,
          child: MaterialApp(
            theme: ThemeData.dark(),
            locale: const Locale('bn'),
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
            home: const RoutineScreen(isTeacher: false),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Routine date picker and cached state remain available', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      SaicAppScope(
        database: db,
        authRepository: _FakeRoutineAuthRepo(),
        academicModulesRepository: _FakeRoutineModulesRepo(),
        hydratePreferences: false,
        autoCheckAppGate: false,
        autoRestoreAuth: false,
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: RoutineScreen(isTeacher: false),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Showing offline cached data'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
