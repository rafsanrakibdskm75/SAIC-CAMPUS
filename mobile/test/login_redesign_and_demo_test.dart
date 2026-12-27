import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/app.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/demo/saic_demo_session.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/features/dashboard/presentation/student_home_screen.dart';
import 'package:saic_campus/features/teacher/presentation/teacher_home_screen.dart';

class _EmptyTokenStorage extends SecureTokenStorage {
  @override
  Future<String?> readAccessToken() async => null;

  @override
  Future<String?> readCachedUserJson() async => null;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> saveCachedUserJson(String userJson) async {}

  @override
  Future<void> clearTokens() async {}
}

Future<void> _pumpLoginApp(WidgetTester tester) async {
  SaicDemoSession.clear();
  addTearDown(SaicDemoSession.clear);

  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);

  await tester.pumpWidget(
    SaicAppScope(
      database: db,
      tokenStorage: _EmptyTokenStorage(),
      hydratePreferences: false,
      autoCheckAppGate: false,
      child: const SaicCampusApp(),
    ),
  );
  await tester.pump(const Duration(milliseconds: 1450));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Sign In screen matches redesigned options and Demo opens Student/Teacher popup',
    (tester) async {
      await _pumpLoginApp(tester);

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign in with Email / ID'), findsOneWidget);
      expect(find.text('Sign in with Phone'), findsOneWidget);
      expect(find.text('Demo Mode'), findsOneWidget);
      expect(find.textContaining('Sign up'), findsOneWidget);

      await tester.tap(find.text('Demo Mode'));
      await tester.pumpAndSettle();

      expect(find.text('Demo Mode'), findsWidgets);
      expect(find.text('As Student'), findsOneWidget);
      expect(find.text('As Teacher'), findsOneWidget);
    },
  );

  testWidgets(
    'Demo -> As Student opens verified Student Home without verification',
    (tester) async {
      await _pumpLoginApp(tester);

      await tester.tap(find.text('Demo Mode'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('As Student'));
      await tester.pumpAndSettle();

      expect(find.byType(StudentHomeScreen), findsOneWidget);
      expect(find.text('Md. Sakib Hasan'), findsWidgets);
      expect(find.textContaining('SIMT-2025-002'), findsOneWidget);
      expect(find.text('My Courses'), findsOneWidget);
      expect(find.text('Class Schedule'), findsOneWidget);
      expect(find.text('Latest Notice'), findsOneWidget);
      expect(find.text('Verification Pending'), findsNothing);
    },
  );

  testWidgets(
    'Demo -> As Teacher opens verified Teacher Home without verification',
    (tester) async {
      await _pumpLoginApp(tester);

      await tester.tap(find.text('Demo Mode'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('As Teacher'));
      await tester.pumpAndSettle();

      expect(find.byType(TeacherHomeScreen), findsOneWidget);
      expect(find.text('Engr. Arifur Rahman'), findsOneWidget);
      expect(find.text('My Classes'), findsWidgets);
      expect(find.text("Today's Teaching Schedule"), findsOneWidget);
      expect(find.text('Account Setup Pending'), findsNothing);
    },
  );
}
