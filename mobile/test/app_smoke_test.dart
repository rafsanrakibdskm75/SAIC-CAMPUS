import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/app.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/localization/locale_cubit.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';

Future<void> _pumpUntilLoginVisible(WidgetTester tester) async {
  final emailPill = find.text('Sign in with Email / ID');
  for (var frame = 0; frame < 40 && emailPill.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(emailPill, findsOneWidget);
}

class _IdleAuthRepository implements AuthRepository {
  @override
  Future<UserSummaryDto?> restoreSession() async => null;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {}

  @override
  Future<AcademicCatalogDto> fetchAcademicCatalog() {
    throw UnimplementedError();
  }

  @override
  Future<void> registerStudent(StudentRegistrationInput input) {
    throw UnimplementedError();
  }

  @override
  Future<VerificationStatusDto> fetchVerificationStatus() {
    throw UnimplementedError();
  }

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() {
    throw UnimplementedError();
  }

  @override
  Future<TeacherAssignmentsResponseDto> fetchTeacherAssignments() {
    throw UnimplementedError();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchTeacherClassRoster(String sectionId) {
    throw UnimplementedError();
  }
}

class _TestSecureTokenStorage extends SecureTokenStorage {
  @override
  Future<String?> readAccessToken() async => null;

  @override
  Future<String?> readCachedUserJson() async => null;
}

void main() {
  testWidgets(
    'SaicCampusApp boots with ProviderScope, GoRouter, SaicTheme, and bilingual l10n',
    (tester) async {
      final memoryDb = AppDatabase(NativeDatabase.memory());
      addTearDown(memoryDb.close);

      final localeCubit = LocaleCubit(
        initialLocale: const Locale('en'),
        hydrate: false,
      );
      addTearDown(localeCubit.close);

      await tester.pumpWidget(
        SaicAppScope(
          database: memoryDb,
          authRepository: _IdleAuthRepository(),
          tokenStorage: _TestSecureTokenStorage(),
          localeCubit: localeCubit,
          hydratePreferences: false,
          autoCheckAppGate: false,
          child: const SaicCampusApp(),
        ),
      );
      await _pumpUntilLoginVisible(tester);

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Demo Mode'), findsOneWidget);

      await tester.tap(find.text('Sign in with Email / ID'));
      await tester.pumpAndSettle();

      expect(find.text('Sign In'), findsWidgets);
      expect(find.text('Forgot Password?'), findsOneWidget);

      localeCubit.setLocale(const Locale('bn'));
      await tester.pumpAndSettle();

      expect(find.text('সাইন ইন'), findsWidgets);
      expect(find.text('সাইন ইন করুন'), findsOneWidget);
    },
  );
}
