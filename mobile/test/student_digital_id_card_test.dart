import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/features/authentication/application/auth_bloc.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/notifications/application/push_notification_service.dart';
import 'package:saic_campus/features/notifications/data/notifications_repository.dart';
import 'package:saic_campus/features/profile/presentation/digital_id_card_screen.dart';
import 'package:saic_campus/features/profile/presentation/widgets/student_id_card_exporter.dart';
import 'package:saic_campus/features/profile/presentation/widgets/student_id_card_widget.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _MemSecureStorage extends SecureTokenStorage {
  @override
  Future<String?> readAccessToken() async => 'test-token';

  @override
  Future<String?> readCachedUserJson() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> saveCachedUserJson(String userJson) async {}
}

class _FakeAuthRepo implements AuthRepository {
  _FakeAuthRepo(this.user);

  final UserSummaryDto user;

  @override
  Future<UserSummaryDto?> restoreSession() async => user;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) async => user;

  @override
  Future<void> logout() async {}

  @override
  Future<AcademicCatalogDto> fetchAcademicCatalog() async =>
      const AcademicCatalogDto(
        programs: [],
        departments: [],
        sessions: [],
        terms: [],
        batches: [],
        sections: [],
      );

  @override
  Future<void> registerStudent(StudentRegistrationInput input) async {}

  @override
  Future<VerificationStatusDto> fetchVerificationStatus() async =>
      const VerificationStatusDto(accountStatus: 'VERIFIED');

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) async => const VerificationStatusDto(accountStatus: 'VERIFIED');

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async =>
      const StudentAcademicOverviewDto(
        studentIdNumber: 'CST-00000000',
        verifiedStudentIdNumber: 'CST-00000000',
        programName: 'Diploma in Engineering',
        departmentName: 'Computer Science & Technology',
        sessionName: '22-23',
        termName: 'Semester 6',
        batchName: 'CST-22',
        sectionName: 'A',
      );

  @override
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments() async =>
      const TeacherAssignmentsResponseDto(
        designation: '',
        departmentName: '',
        assignments: [],
      );

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherClassRoster(
    String sectionId,
  ) async => const [];
}

void main() {
  group('computeIdCardValidityYear', () {
    test('adds 4 years to 2-digit and 4-digit session codes', () {
      expect(computeIdCardValidityYear('22-23'), 2026);
      expect(computeIdCardValidityYear('2022-23'), 2026);
      expect(computeIdCardValidityYear('2022-2023'), 2026);
      expect(computeIdCardValidityYear('25-26'), 2029);
      expect(computeIdCardValidityYear('2024/2025'), 2028);
      expect(computeIdCardValidityYear(null, fallbackYear: 2026), 2026);
      expect(computeIdCardValidityYear('unknown', fallbackYear: 2027), 2027);
    });
  });

  group('buildStudentIdCardPngFileName', () {
    test('sanitizes ID number and includes card side', () {
      expect(
        buildStudentIdCardPngFileName(
          idNumber: 'CST-00000000',
          isBackSide: false,
        ),
        'SAIC-ID-CST-00000000-front.png',
      );
      expect(
        buildStudentIdCardPngFileName(idNumber: 'CST 00/12', isBackSide: true),
        'SAIC-ID-CST0012-back.png',
      );
    });
  });

  testWidgets(
    'Student DigitalIdCardScreen flips between front and back and exports PNG',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(420, 860);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const student = UserSummaryDto(
        id: 'stu-1',
        email: 'student@simt.edu.bd',
        fullName: 'Md. Student Name',
        accountStatus: 'VERIFIED',
        roles: <String>['STUDENT'],
        permissions: <String>[],
        studentIdNumber: 'CST-00000000',
        uniqueId: 'CST-00000000',
        departmentCode: 'CST',
        departmentName: 'Computer Science & Technology',
        sessionCode: '22-23',
        bloodGroup: 'O+',
      );

      final authRepo = _FakeAuthRepo(student);
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/api/v1'));
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final notifRepo = NotificationsRepository(dio, db);
      final pushService = PushNotificationService(notifRepo);
      addTearDown(pushService.dispose);
      final authBloc = AuthBloc(
        repository: authRepo,
        tokenStorage: _MemSecureStorage(),
        database: db,
        pushService: pushService,
        autoRestore: false,
      )..add(const AuthRestoreRequested());
      addTearDown(() async {
        await authBloc.close().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
      });

      Uint8List? exportedBytes;
      String? exportedFileName;

      await tester.pumpWidget(
        SaicAppScope(
          authRepository: authRepo,
          dio: dio,
          database: db,
          tokenStorage: _MemSecureStorage(),
          notificationsRepository: notifRepo,
          pushNotificationService: pushService,
          authBloc: authBloc,
          hydratePreferences: false,
          autoCheckAppGate: false,
          autoRestoreAuth: false,
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DigitalIdCardScreen(
              onSaveIdCardPng: (bytes, fileName) async {
                exportedBytes = bytes;
                exportedFileName = fileName;
                return '/tmp/$fileName';
              },
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();

      // Front side is visible initially with dynamic student details + fixed labels.
      expect(find.byKey(const Key('student-id-card-front')), findsOneWidget);
      expect(find.byKey(const Key('student-id-card-back')), findsNothing);
      expect(find.text('SAIC INSTITUTE OF MANAGEMENT'), findsOneWidget);
      expect(find.text('IDENTITY CARD'), findsOneWidget);
      expect(find.text('Md. Student Name'), findsOneWidget);
      expect(find.text('Computer Science & Technology'), findsOneWidget);
      expect(find.text('CST-00000000'), findsOneWidget);
      expect(find.text('22-23'), findsOneWidget);
      expect(find.text('O+'), findsOneWidget);
      expect(find.text('Authorized Signature'), findsOneWidget);
      expect(find.text('Download PDF (Front & Back)'), findsOneWidget);

      // Export both Front and Back sides as a single print-ready PDF.
      await tester.runAsync(() async {
        await tester.tap(find.text('Download PDF (Front & Back)'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 350));
      });
      await tester.pumpAndSettle();

      expect(exportedFileName, 'SAIC-ID-CST-00000000-front-back.pdf');
      expect(exportedBytes, isNotNull);
      expect(exportedBytes!.length, greaterThan(500));
      // Verify PDF magic signature: %PDF-1.4
      expect(String.fromCharCodes(exportedBytes!.sublist(0, 8)), '%PDF-1.4');
      expect(
        find.text(
          'ID Card PDF (Front & Back) saved (SAIC-ID-CST-00000000-front-back.pdf).',
        ),
        findsOneWidget,
      );

      // Tap card to flip to Back side.
      await tester.tap(find.byKey(const Key('student-id-card-flip-target')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('student-id-card-back')), findsOneWidget);
      expect(find.byKey(const Key('student-id-card-front')), findsNothing);
      expect(find.text('This ID Card is valid up to-2026'), findsOneWidget);
      expect(
        find.text('If you found, please return this card to:'),
        findsOneWidget,
      );
      expect(find.text('M/3, Section-14'), findsOneWidget);
      expect(find.text('Web: simt.edu.bd'), findsOneWidget);
      expect(find.text('Download PDF (Front & Back)'), findsOneWidget);

      // Tap card again to flip back to Front side.
      await tester.tap(find.byKey(const Key('student-id-card-flip-target')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('student-id-card-front')), findsOneWidget);
      expect(find.byKey(const Key('student-id-card-back')), findsNothing);
    },
  );
}
