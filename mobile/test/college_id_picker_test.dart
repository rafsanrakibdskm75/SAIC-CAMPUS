import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/authentication/presentation/college_id_picker.dart';
import 'package:saic_campus/features/authentication/presentation/student_registration_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _StubCatalogAuthRepo implements AuthRepository {
  @override
  Future<AcademicCatalogDto> fetchAcademicCatalog() async {
    return const AcademicCatalogDto(
      programs: <AcademicNodeDto>[
        AcademicNodeDto(id: 'p1', name: 'Diploma', code: 'DIPL'),
      ],
      departments: <AcademicNodeDto>[
        AcademicNodeDto(id: 'd1', name: 'CST', code: 'CST', programId: 'p1'),
      ],
      sessions: <AcademicNodeDto>[
        AcademicNodeDto(id: 's1', name: '2025-26', code: '2025-26'),
      ],
      terms: <AcademicNodeDto>[
        AcademicNodeDto(id: 't1', name: '1st Sem', sessionId: 's1'),
      ],
      batches: <AcademicNodeDto>[
        AcademicNodeDto(
          id: 'b1',
          name: 'CST-25',
          code: 'CST-25',
          departmentId: 'd1',
          sessionId: 's1',
        ),
      ],
      sections: <AcademicNodeDto>[
        AcademicNodeDto(id: 'sec1', name: 'Section A', batchId: 'b1'),
      ],
    );
  }

  @override
  Future<UserSummaryDto?> restoreSession() async => null;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) => throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<void> registerStudent(StudentRegistrationInput input) async {}

  @override
  Future<VerificationStatusDto> fetchVerificationStatus() =>
      throw UnimplementedError();

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) => throw UnimplementedError();

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() =>
      throw UnimplementedError();

  @override
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments() =>
      throw UnimplementedError();

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherClassRoster(
    String sectionId,
  ) => throw UnimplementedError();
}

void main() {
  group('validateCollegeIdFile', () {
    test('accepts valid jpg, jpeg, png, and webp files within 5 MB limit', () {
      final sampleBytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
      for (final ext in <String>['jpg', 'JPEG', 'png', 'webp']) {
        final picked = validateCollegeIdFile(
          filename: 'college_id.$ext',
          bytes: sampleBytes,
        );
        expect(picked.filename, 'college_id.$ext');
        expect(picked.bytes, sampleBytes);
      }
    });

    test('rejects unsupported file extensions', () {
      final sampleBytes = Uint8List.fromList(<int>[1, 2, 3, 4]);
      expect(
        () =>
            validateCollegeIdFile(filename: 'document.pdf', bytes: sampleBytes),
        throwsA(isA<CollegeIdPickerException>()),
      );
      expect(
        () => validateCollegeIdFile(filename: 'noext', bytes: sampleBytes),
        throwsA(isA<CollegeIdPickerException>()),
      );
    });

    test('rejects empty files and files exceeding 5 MB limit', () {
      expect(
        () => validateCollegeIdFile(filename: 'id.png', bytes: Uint8List(0)),
        throwsA(isA<CollegeIdPickerException>()),
      );

      final oversized = Uint8List(maxCollegeIdBytes + 1);
      expect(
        () => validateCollegeIdFile(filename: 'id.png', bytes: oversized),
        throwsA(isA<CollegeIdPickerException>()),
      );
    });
  });

  testWidgets(
    'StudentRegistrationScreen handles picker cancellation and validation errors',
    (tester) async {
      final memoryDb = AppDatabase(NativeDatabase.memory());
      addTearDown(memoryDb.close);

      var mode = 'cancel';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(memoryDb),
            authRepositoryProvider.overrideWithValue(_StubCatalogAuthRepo()),
            collegeIdPickerProvider.overrideWithValue(() async {
              if (mode == 'cancel') return null;
              if (mode == 'error') {
                throw const CollegeIdPickerException(
                  'Image exceeds the 5 MB upload limit.',
                );
              }
              return PickedCollegeIdFile(
                bytes: Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47]),
                filename: 'real_id.png',
              );
            }),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: StudentRegistrationScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to Attach College ID Image button and tap while cancelled
      final attachBtn = find.text('Attach College ID Image');
      await tester.ensureVisible(attachBtn);
      await tester.tap(attachBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('College ID image attached'), findsNothing);

      // Trigger oversized/unsupported error
      mode = 'error';
      await tester.tap(attachBtn);
      await tester.pumpAndSettle();
      expect(find.text('Image exceeds the 5 MB upload limit.'), findsOneWidget);

      // Trigger valid selection
      mode = 'ok';
      await tester.tap(attachBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('real_id.png'), findsOneWidget);
      expect(find.text('Image exceeds the 5 MB upload limit.'), findsNothing);
    },
  );
}
