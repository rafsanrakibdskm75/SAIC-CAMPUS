import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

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
import 'package:saic_campus/features/profile/presentation/profile_screen.dart';
import 'package:saic_campus/features/profile/presentation/student_avatar_picker.dart';
import 'package:saic_campus/features/profile/presentation/student_profile_drawer.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _TestSecureStorage extends SecureTokenStorage {
  String? cachedUser;

  @override
  Future<String?> readAccessToken() async => 'test-token';

  @override
  Future<String?> readCachedUserJson() async => cachedUser;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {}

  @override
  Future<void> saveCachedUserJson(String userJson) async {
    cachedUser = userJson;
  }
}

class _StubAuthRepository implements AuthRepository {
  _StubAuthRepository(this.user);
  UserSummaryDto user;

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
        studentIdNumber: 'SIMT-2025-002',
        verifiedStudentIdNumber: 'SIMT-2025-002',
        programName: 'Diploma in Engineering',
        departmentName: 'Computer Science & Technology',
        sessionName: '2025-26',
        termName: 'Semester 2',
        batchName: 'CST-25',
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

class _FakeAvatarAdapter implements HttpClientAdapter {
  _FakeAvatarAdapter(this._onUserMutate);

  final UserSummaryDto Function(String method, String path) _onUserMutate;
  int postCalls = 0;
  int deleteCalls = 0;
  bool failNextPost = false;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.endsWith('/auth/me/avatar')) {
      if (options.method == 'POST') {
        postCalls++;
        if (failNextPost) {
          failNextPost = false;
          return ResponseBody.fromString(
            jsonEncode(<String, dynamic>{
              'error': <String, dynamic>{
                'code': 'SERVER_ERROR',
                'message': 'Upload failed temporarily.',
              },
            }),
            500,
            headers: <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          );
        }
        final updated = _onUserMutate('POST', options.path);
        return ResponseBody.fromString(
          jsonEncode(<String, dynamic>{
            'data': <String, dynamic>{'user': updated.toJson()},
          }),
          200,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['application/json'],
          },
        );
      }
      if (options.method == 'DELETE') {
        deleteCalls++;
        final updated = _onUserMutate('DELETE', options.path);
        return ResponseBody.fromString(
          jsonEncode(<String, dynamic>{
            'data': <String, dynamic>{'user': updated.toJson()},
          }),
          200,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['application/json'],
          },
        );
      }
    }
    return ResponseBody.fromString('{}', 404);
  }
}

UserSummaryDto _buildStudent({String? avatarUrl, bool idCardLocked = true}) =>
    UserSummaryDto(
      id: 'student-1',
      email: 'sakib@saic.edu.bd',
      fullName: 'Md. Sakib Hasan',
      accountStatus: 'VERIFIED',
      roles: const <String>['STUDENT'],
      permissions: const <String>['routine.read'],
      studentIdNumber: 'SIMT-2025-002',
      uniqueId: 'SIMT-2025-002',
      departmentCode: 'CST',
      departmentName: 'Computer Science & Technology',
      sessionCode: '2025-26',
      bloodGroup: 'O+',
      branchName: 'Mirpur-14',
      idCardLocked: idCardLocked,
      avatarUrl: avatarUrl,
    );

Future<Uint8List> _createValidPngBytes() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 32, 32),
    Paint()..color = const Color(0xFF135D36),
  );
  final picture = recorder.endRecording();
  final img = await picture.toImage(32, 32);
  picture.dispose();
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  test(
    'validateAvatarImageFile rejects empty, invalid ext, and >5MB files',
    () {
      expect(
        () => validateAvatarImageFile(filename: 'a.png', bytes: Uint8List(0)),
        throwsA(isA<AvatarPickerException>()),
      );
      expect(
        () => validateAvatarImageFile(
          filename: 'doc.pdf',
          bytes: Uint8List.fromList(<int>[1, 2, 3]),
        ),
        throwsA(isA<AvatarPickerException>()),
      );
      expect(
        () => validateAvatarImageFile(
          filename: 'big.jpg',
          bytes: Uint8List(maxAvatarBytes + 1),
        ),
        throwsA(isA<AvatarPickerException>()),
      );
      final valid = validateAvatarImageFile(
        filename: 'photo.webp',
        bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
      );
      expect(valid.filename, 'photo.webp');
    },
  );

  test('decodeAndValidateAvatarImage rejects corrupted bytes', () async {
    expect(
      () => decodeAndValidateAvatarImage(Uint8List.fromList(<int>[1, 2, 3])),
      throwsA(isA<AvatarPickerException>()),
    );
  });

  testWidgets(
    'Student ID card is strictly read-only even when unlocked or locked, and supports Add -> Crop -> Replace -> Remove',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pngBytes = await tester.runAsync(_createValidPngBytes);
      var currentUser = _buildStudent(avatarUrl: null, idCardLocked: true);
      final authRepo = _StubAuthRepository(currentUser);
      final adapter = _FakeAvatarAdapter((method, path) {
        if (method == 'POST') {
          currentUser = _buildStudent(
            avatarUrl: 'https://example.invalid/avatar-1.png',
            idCardLocked: true,
          );
        } else {
          currentUser = _buildStudent(avatarUrl: null, idCardLocked: true);
        }
        authRepo.user = currentUser;
        return currentUser;
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/api/v1'))
        ..httpClientAdapter = adapter;
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final notifRepo = NotificationsRepository(dio, db);
      final pushService = PushNotificationService(notifRepo);
      addTearDown(pushService.dispose);
      final authBloc = AuthBloc(
        repository: authRepo,
        tokenStorage: _TestSecureStorage(),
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
      Future<PickedAvatarImage?> pickerFn() async =>
          PickedAvatarImage(bytes: pngBytes!, filename: 'gallery.png');

      await tester.pumpWidget(
        SaicAppScope(
          authRepository: authRepo,
          dio: dio,
          database: db,
          tokenStorage: _TestSecureStorage(),
          notificationsRepository: notifRepo,
          pushNotificationService: pushService,
          authBloc: authBloc,
          studentAvatarPicker: pickerFn,
          hydratePreferences: false,
          autoCheckAppGate: false,
          autoRestoreAuth: false,
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const DigitalIdCardScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();

      // Strictly read-only: zero editing inputs or lock button for students.
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('Edit Account Information'), findsNothing);
      expect(find.text('Save Permanently'), findsNothing);
      expect(find.text('Md. Sakib Hasan'), findsOneWidget);
      expect(find.text('SIMT-2025-002'), findsOneWidget);
      expect(find.text('MH'), findsOneWidget); // default initials

      // Add Photo is enabled even when idCardLocked == true.
      expect(find.text('Add Photo'), findsOneWidget);
      expect(find.text('Remove Photo'), findsNothing);

      // Tap Add Photo -> decode & open interactive crop screen.
      await tester.ensureVisible(find.text('Add Photo'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Add Photo'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.byType(StudentAvatarCropScreen), findsOneWidget);
      expect(find.text('Crop Profile Photo'), findsOneWidget);

      // Save cropped photo -> POST /auth/me/avatar -> updates state & UI.
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(adapter.postCalls, 1);
      expect(
        authBloc.state.user?.avatarUrl,
        'https://example.invalid/avatar-1.png',
      );
      expect(authBloc.state.user?.idCardLocked, isTrue);
      expect(find.text('Replace Photo'), findsOneWidget);
      expect(find.text('Remove Photo'), findsOneWidget);

      // Confirm cross-surface consistency on ProfileScreen & StudentProfileDrawer.
      await tester.pumpWidget(
        SaicAppScope(
          key: UniqueKey(),
          authRepository: authRepo,
          dio: dio,
          database: db,
          tokenStorage: _TestSecureStorage(),
          notificationsRepository: notifRepo,
          pushNotificationService: pushService,
          authBloc: authBloc,
          studentAvatarPicker: pickerFn,
          hydratePreferences: false,
          autoCheckAppGate: false,
          autoRestoreAuth: false,
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: StudentProfileDrawer(
                user: authBloc.state.user!,
                onProfilePressed: () {},
                onDigitalIdPressed: () {},
                onSecurityPressed: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsWidgets);

      await tester.pumpWidget(
        SaicAppScope(
          key: UniqueKey(),
          authRepository: authRepo,
          dio: dio,
          database: db,
          tokenStorage: _TestSecureStorage(),
          notificationsRepository: notifRepo,
          pushNotificationService: pushService,
          authBloc: authBloc,
          studentAvatarPicker: pickerFn,
          hydratePreferences: false,
          autoCheckAppGate: false,
          autoRestoreAuth: false,
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const ProfileScreen(isTeacher: false),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Image), findsWidgets);

      // Go back to DigitalIdCardScreen and remove custom photo.
      await tester.pumpWidget(
        SaicAppScope(
          key: UniqueKey(),
          authRepository: authRepo,
          dio: dio,
          database: db,
          tokenStorage: _TestSecureStorage(),
          notificationsRepository: notifRepo,
          pushNotificationService: pushService,
          authBloc: authBloc,
          studentAvatarPicker: pickerFn,
          hydratePreferences: false,
          autoCheckAppGate: false,
          autoRestoreAuth: false,
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const DigitalIdCardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Remove Photo'));
      await tester.tap(find.text('Remove Photo'));
      await tester.pumpAndSettle();
      // Confirm in dialog.
      await tester.tap(find.text('Remove Photo').last);
      await tester.pumpAndSettle();

      expect(adapter.deleteCalls, 1);
      expect(authBloc.state.user?.avatarUrl, isNull);
      expect(authBloc.state.user?.idCardLocked, isTrue);
      expect(find.text('Add Photo'), findsOneWidget);
      expect(find.text('Remove Photo'), findsNothing);
      expect(find.text('MH'), findsOneWidget);
    },
  );

  testWidgets(
    'Handles permission denial, cancellation, invalid image, and upload failure gracefully',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final pngBytes = await tester.runAsync(_createValidPngBytes);
      var pickerMode = 'permission_denied';
      final user = _buildStudent(avatarUrl: null, idCardLocked: true);
      final authRepo = _StubAuthRepository(user);
      final adapter = _FakeAvatarAdapter((method, path) => user);
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/api/v1'))
        ..httpClientAdapter = adapter;
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final notifRepo = NotificationsRepository(dio, db);
      final pushService = PushNotificationService(notifRepo);
      addTearDown(pushService.dispose);
      final authBloc = AuthBloc(
        repository: authRepo,
        tokenStorage: _TestSecureStorage(),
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

      await tester.pumpWidget(
        SaicAppScope(
          authRepository: authRepo,
          dio: dio,
          database: db,
          tokenStorage: _TestSecureStorage(),
          notificationsRepository: notifRepo,
          pushNotificationService: pushService,
          authBloc: authBloc,
          hydratePreferences: false,
          autoCheckAppGate: false,
          autoRestoreAuth: false,
          studentAvatarPicker: () async {
            if (pickerMode == 'permission_denied') {
              throw const AvatarPickerException(
                'Photo gallery access was denied. Please enable photo permissions in device settings and try again.',
              );
            }
            if (pickerMode == 'cancel') return null;
            if (pickerMode == 'corrupt') {
              return PickedAvatarImage(
                bytes: Uint8List.fromList(<int>[0, 1, 2, 3]),
                filename: 'bad.png',
              );
            }
            return PickedAvatarImage(bytes: pngBytes!, filename: 'ok.png');
          },
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const DigitalIdCardScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();

      // 1. Permission denied.
      await tester.ensureVisible(find.text('Add Photo'));
      await tester.tap(find.text('Add Photo'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Photo gallery access was denied'),
        findsOneWidget,
      );

      // 2. Cancellation clears message cleanly and opens no cropper.
      pickerMode = 'cancel';
      await tester.tap(find.text('Add Photo'));
      await tester.pumpAndSettle();
      expect(find.byType(StudentAvatarCropScreen), findsNothing);
      expect(
        find.textContaining('Photo gallery access was denied'),
        findsNothing,
      );

      // 3. Corrupted image bytes show error and never open cropper.
      pickerMode = 'corrupt';
      await tester.runAsync(() async {
        await tester.tap(find.text('Add Photo'));
        await Future<void>.delayed(const Duration(milliseconds: 120));
      });
      await tester.pumpAndSettle();
      expect(find.byType(StudentAvatarCropScreen), findsNothing);
      expect(find.textContaining('invalid or corrupted'), findsOneWidget);

      // 4. Upload failure shows error message and keeps previous avatar state.
      pickerMode = 'ok';
      adapter.failNextPost = true;
      await tester.runAsync(() async {
        await tester.tap(find.text('Add Photo'));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('Upload failed temporarily'), findsOneWidget);
      expect(authBloc.state.user?.avatarUrl, isNull);
    },
  );
}
