import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/network/dto/notification_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/core/widgets/saic_app_bar.dart';
import 'package:saic_campus/features/authentication/application/auth_bloc.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/notifications/application/push_notification_service.dart';
import 'package:saic_campus/features/notifications/data/notifications_repository.dart';
import 'package:saic_campus/features/notifications/presentation/notification_preferences_screen.dart';
import 'package:saic_campus/features/notifications/presentation/notifications_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _FakeNotificationsRepo extends NotificationsRepository {
  _FakeNotificationsRepo({
    required this.response,
    required this.prefs,
  }) : super(Dio(), AppDatabase(NativeDatabase.memory()));

  final NotificationListResponseDto response;
  final List<NotificationPreferenceDto> prefs;
  bool markAllCalled = false;

  @override
  Future<NotificationListResponseDto> fetchNotifications({
    required String userId,
    bool unreadOnly = false,
    int page = 1,
    int limit = 30,
  }) async => response;

  @override
  Future<int> fetchUnreadCount() async => response.unreadCount;

  @override
  Future<void> markAllRead() async {
    markAllCalled = true;
  }

  @override
  Future<List<NotificationPreferenceDto>> fetchPreferences() async => prefs;

  @override
  Future<List<NotificationPreferenceDto>> updatePreferences(
    List<NotificationPreferenceDto> preferences,
  ) async => preferences;
}

class _FakeAuthRepo extends Fake implements AuthRepository {
  @override
  Future<UserSummaryDto?> restoreSession() async => const UserSummaryDto(
    id: 'u-1',
    email: 'student@saic.edu.bd',
    fullName: 'Rafi Student',
    accountStatus: 'VERIFIED',
    roles: ['STUDENT'],
    permissions: [],
  );
}

class _MemStorage extends SecureTokenStorage {
  @override
  Future<String?> readAccessToken() async => 'test-token';
  @override
  Future<String?> readCachedUserJson() async => null;
}

Widget _wrap(Widget child, {NotificationsRepository? notificationsRepo}) {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  final authRepo = _FakeAuthRepo();
  final notifRepo =
      notificationsRepo ??
      _FakeNotificationsRepo(
        response: const NotificationListResponseDto(
          items: <AppNotificationDto>[],
          unreadCount: 0,
          total: 0,
        ),
        prefs: const <NotificationPreferenceDto>[],
      );
  final authBloc = AuthBloc(
    repository: authRepo,
    tokenStorage: _MemStorage(),
    database: db,
    pushService: PushNotificationService(notifRepo),
    autoRestore: false,
  )..add(const AuthRestoreRequested());
  addTearDown(() async {
    await authBloc.close().timeout(
      const Duration(seconds: 1),
      onTimeout: () {},
    );
  });

  return SaicAppScope(
    database: db,
    authRepository: authRepo,
    notificationsRepository: notifRepo,
    authBloc: authBloc,
    hydratePreferences: false,
    autoCheckAppGate: false,
    autoRestoreAuth: false,
    child: MaterialApp(
      theme: SaicTheme.light(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void main() {
  group('B: Notification Deep-Link Validation', () {
    test('enforces role-aware route allowlist', () {
      expect(
        isAllowedNotificationRoute('/student/notices', isTeacher: false),
        isTrue,
      );
      expect(
        isAllowedNotificationRoute('/teacher/routine', isTeacher: false),
        isFalse,
      );
      expect(
        isAllowedNotificationRoute('/teacher/routine', isTeacher: true),
        isTrue,
      );
      expect(
        isAllowedNotificationRoute('https://evil.example', isTeacher: false),
        isFalse,
      );
      expect(
        isAllowedNotificationRoute('/student/../admin', isTeacher: false),
        isFalse,
      );
    });
  });

  group('B: SaicPortalAppBar Badge & Notification Screens', () {
    testWidgets('shows unread badge count when > 0', (tester) async {
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            appBar: SaicPortalAppBar(
              title: 'Home',
              unreadNotificationsCount: 3,
              onNotificationsPressed: () {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('renders empty state when there are no notifications', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepo(
        response: const NotificationListResponseDto(
          items: <AppNotificationDto>[],
          unreadCount: 0,
          total: 0,
        ),
        prefs: const <NotificationPreferenceDto>[],
      );

      await tester.pumpWidget(
        _wrap(
          const NotificationsScreen(isTeacher: false),
          notificationsRepo: repo,
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();

      expect(find.text('No notifications yet'), findsOneWidget);
    });

    testWidgets('renders notification items and mark-all-read action', (
      tester,
    ) async {
      final repo = _FakeNotificationsRepo(
        response: NotificationListResponseDto(
          items: [
            AppNotificationDto(
              id: 'n-1',
              category: 'NOTICE',
              type: 'NOTICE_PUBLISHED',
              title: 'Midterm Schedule',
              body: 'Exam starts next week.',
              deepLinkRoute: '/student/notices',
              createdAt: DateTime.utc(2026, 11, 27, 10, 0),
            ),
          ],
          unreadCount: 1,
          total: 1,
        ),
        prefs: const <NotificationPreferenceDto>[],
      );

      await tester.pumpWidget(
        _wrap(
          const NotificationsScreen(isTeacher: false),
          notificationsRepo: repo,
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();

      expect(find.text('Midterm Schedule'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);

      await tester.tap(find.text('Mark all read'));
      await tester.pump();
      expect(repo.markAllCalled, isTrue);
    });

    testWidgets('renders notification preferences toggles', (tester) async {
      final repo = _FakeNotificationsRepo(
        response: const NotificationListResponseDto(
          items: <AppNotificationDto>[],
          unreadCount: 0,
          total: 0,
        ),
        prefs: const [
          NotificationPreferenceDto(
            category: 'NOTICE',
            inAppEnabled: true,
            pushEnabled: true,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          const NotificationPreferencesScreen(),
          notificationsRepo: repo,
        ),
      );
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();

      expect(find.text('Notices'), findsOneWidget);
      expect(find.text('In-app notifications'), findsOneWidget);
      expect(find.text('Push notifications'), findsOneWidget);
    });

    test('falls back to Drift cache when offline', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final offlineDio = Dio();
      offlineDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
          },
        ),
      );

      final repo = NotificationsRepository(offlineDio, db);
      await db.upsertCacheEntry(
        cacheKey: AppDatabase.scopedKey('u-1', 'notifications_p1'),
        payloadJson: jsonEncode(<String, dynamic>{
          'items': [
            {
              'id': 'cached-1',
              'category': 'NOTICE',
              'type': 'NOTICE_PUBLISHED',
              'title': 'Cached Notice',
              'body': 'Offline body',
              'createdAt': '2026-11-27T10:00:00.000Z',
            },
          ],
          'unreadCount': 1,
          'total': 1,
        }),
        cachedAtUtc: DateTime.now().toUtc(),
      );

      final res = await repo.fetchNotifications(userId: 'u-1');
      expect(res.isFromCache, isTrue);
      expect(res.items.single.title, 'Cached Notice');
    });
  });
}
