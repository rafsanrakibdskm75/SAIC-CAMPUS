import 'package:bloc_test/bloc_test.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saic_campus/core/bloc/async_data_cubit.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/academic_module_dtos.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/core/network/dto/notification_dtos.dart';
import 'package:saic_campus/core/storage/secure_token_storage.dart';
import 'package:saic_campus/features/academic_modules/data/academic_modules_repository.dart';
import 'package:saic_campus/features/authentication/application/auth_bloc.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/dashboard/application/student_home_cubit.dart';
import 'package:saic_campus/features/messages/application/messages_bloc.dart';
import 'package:saic_campus/features/messages/data/messages_repository.dart';
import 'package:saic_campus/features/notifications/application/notifications_bloc.dart';
import 'package:saic_campus/features/notifications/application/push_notification_service.dart';
import 'package:saic_campus/features/notifications/data/notifications_repository.dart';
import 'package:saic_campus/features/results/application/student_results_cubit.dart';

class _TestUserStorage extends SecureTokenStorage {
  String? token;
  String? cached;
  bool cleared = false;

  @override
  Future<String?> readAccessToken() async => token;

  @override
  Future<String?> readCachedUserJson() async => cached;

  @override
  Future<void> clearTokens() async {
    cleared = true;
    token = null;
    cached = null;
  }

  @override
  Future<void> saveCachedUserJson(String userJson) async {
    cached = userJson;
  }
}

class _FakeAuthRepo extends Fake implements AuthRepository {
  UserSummaryDto? sessionUser;
  AuthFailure? loginFailure;
  bool logoutCalled = false;

  @override
  Future<UserSummaryDto?> restoreSession() async => sessionUser;

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) async {
    if (loginFailure != null) throw loginFailure!;
    return sessionUser!;
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
  }

  @override
  Future<StudentAcademicOverviewDto> fetchStudentAcademicOverview() async =>
      const StudentAcademicOverviewDto(
        studentIdNumber: 'SIMT-101',
        programName: 'Diploma in Engineering',
        departmentName: 'CST',
        sessionName: '2025-26',
        termName: '1st Semester',
        batchName: 'CST-25',
        sectionName: 'A',
      );
}

class _FakeNotifRepo extends Fake implements NotificationsRepository {
  int unread = 2;
  bool markAllCalled = false;
  bool failList = false;

  @override
  Future<int> fetchUnreadCount() async => unread;

  @override
  Future<NotificationListResponseDto> fetchNotifications({
    required String userId,
    bool unreadOnly = false,
    int page = 1,
    int limit = 30,
  }) async {
    if (failList) throw StateError('Notifications offline');
    return NotificationListResponseDto(
      items: [
        AppNotificationDto(
          id: 'n1',
          category: 'NOTICE',
          type: 'NOTICE_PUBLISHED',
          title: 'Holiday',
          body: 'Campus closed',
          createdAt: DateTime.utc(2026, 12, 1),
        ),
      ],
      unreadCount: 1,
      total: 1,
    );
  }

  @override
  Future<void> markAllRead() async {
    markAllCalled = true;
  }
}

class _FakeMessagesRepo extends MessagesRepository {
  _FakeMessagesRepo() : super(Dio());
  bool failSend = false;

  @override
  Future<List<MessageContactDto>> fetchContacts({String query = ''}) async =>
      const [
        MessageContactDto(
          userId: 't1',
          fullName: 'Teacher One',
          email: '',
          role: 'TEACHER',
          uniqueId: '',
          subtitle: 'CST',
          unreadCount: 0,
        ),
      ];

  @override
  Future<List<CampusMessageDto>> fetchThread(String peerUserId) async =>
      const [];

  @override
  Future<CampusMessageDto> sendMessage({
    required String recipientUserId,
    required String body,
  }) async {
    if (failSend) throw StateError('Send failed');
    return CampusMessageDto(
      id: 'm1',
      senderUserId: 'me',
      recipientUserId: recipientUserId,
      isMine: true,
      body: body,
      createdAt: '2026-12-01T10:00:00Z',
    );
  }
}

class _FakeModulesRepo extends Fake implements AcademicModulesRepository {
  @override
  Future<CachedResourceResult<List<RoutineEntryDto>>> fetchStudentRoutineCached(
    String userId,
  ) async => const CachedResourceResult(data: []);

  @override
  Future<CachedResourceResult<StudentAttendanceSummaryDto>>
  fetchStudentAttendanceCached(String userId) async =>
      const CachedResourceResult(
        data: StudentAttendanceSummaryDto(
          totalSessions: 10,
          attendedSessions: 8,
          percentage: 80,
          subjects: [],
          recentRecords: [],
        ),
      );

  @override
  Future<CachedResourceResult<List<NoticeDto>>> fetchStudentNoticesCached(
    String userId,
  ) async => const CachedResourceResult(data: []);

  @override
  Future<List<StudentAssignmentDto>> fetchStudentAssignments() async =>
      const [];

  @override
  Future<List<StudentExamResultDto>> fetchStudentResults() async => const [
    StudentExamResultDto(
      examId: 'r1',
      title: 'Midterm',
      subjectCode: 'CST-101',
      subjectName: 'Computing',
      termName: '1st',
      totalMaxMarks: 100,
      totalObtained: 85,
      gradingConfigured: true,
      letterGrade: 'A+',
      gradePoint: 4.0,
      components: [],
    ),
  ];
}

const _studentUser = UserSummaryDto(
  id: 'u-1',
  email: 'student@saic.edu.bd',
  fullName: 'Rafi Ahmed',
  accountStatus: 'VERIFIED',
  roles: ['STUDENT'],
  permissions: [],
);

void main() {
  late AppDatabase db;
  late _FakeNotifRepo notifRepo;
  late PushNotificationService pushService;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    notifRepo = _FakeNotifRepo();
    pushService = PushNotificationService(notifRepo);
  });

  tearDown(() async {
    pushService.dispose();
    await db.close();
  });

  group('AuthBloc', () {
    blocTest<AuthBloc, AuthState>(
      'emits unauthenticated when login fails with AuthFailure',
      build: () {
        final repo = _FakeAuthRepo()
          ..loginFailure = const AuthFailure('Invalid password', code: 'BAD_PW');
        return AuthBloc(
          repository: repo,
          tokenStorage: _TestUserStorage(),
          database: db,
          pushService: pushService,
          autoRestore: false,
        );
      },
      act: (bloc) => bloc.add(
        const AuthLoginRequested(
          email: 'student@saic.edu.bd',
          password: 'wrong',
        ),
      ),
      expect: () => [
        const AuthState(status: AuthSessionStatus.initializing, isBusy: true),
        const AuthState.unauthenticated(
          errorMessage: 'Invalid password',
          errorCode: 'BAD_PW',
        ),
      ],
    );

    blocTest<AuthBloc, AuthState>(
      'clears tokens and emits unauthenticated on session expiry',
      build: () {
        final storage = _TestUserStorage()..token = 'tok';
        final repo = _FakeAuthRepo()..sessionUser = _studentUser;
        return AuthBloc(
          repository: repo,
          tokenStorage: storage,
          database: db,
          pushService: pushService,
          autoRestore: false,
        );
      },
      act: (bloc) => bloc.add(const AuthSessionExpired()),
      expect: () => [
        const AuthState.unauthenticated(
          errorMessage: 'Your session expired. Please sign in again.',
          errorCode: 'SESSION_EXPIRED',
        ),
      ],
    );
  });

  group('NotificationsBloc', () {
    blocTest<NotificationsBloc, NotificationsState>(
      'loads unread count and notifications list',
      build: () => NotificationsBloc(notifRepo),
      act: (bloc) => bloc
        ..add(const NotificationsUnreadRequested())
        ..add(const NotificationsListRequested(userId: 'u-1')),
      verify: (bloc) {
        expect(bloc.state.unreadCount, 1);
        expect(bloc.state.items.single.title, 'Holiday');
      },
    );

    blocTest<NotificationsBloc, NotificationsState>(
      'exposes error message when list request fails',
      build: () {
        notifRepo.failList = true;
        return NotificationsBloc(notifRepo);
      },
      act: (bloc) => bloc.add(const NotificationsListRequested(userId: 'u-1')),
      verify: (bloc) {
        expect(bloc.state.listError, 'Notifications offline');
      },
    );
  });

  group('MessagesBloc', () {
    blocTest<MessagesBloc, MessagesState>(
      'loads contacts and reports send errors cleanly',
      build: () => MessagesBloc(_FakeMessagesRepo()..failSend = true),
      act: (bloc) async {
        bloc.add(const MessagesContactsRequested());
        await Future<void>.delayed(Duration.zero);
        final peer = bloc.state.contacts.single;
        bloc.add(MessagesThreadOpened(peer));
        bloc.add(const MessagesSent('Hello'));
      },
      wait: const Duration(milliseconds: 20),
      verify: (bloc) {
        expect(bloc.state.contacts.single.fullName, 'Teacher One');
        expect(bloc.state.sendError, 'Send failed');
      },
    );
  });

  group('StudentHomeCubit', () {
    blocTest<StudentHomeCubit, StudentHomeState>(
      'loads overview, attendance, and results into AsyncSuccess',
      build: () => StudentHomeCubit(
        authRepository: _FakeAuthRepo(),
        modulesRepository: _FakeModulesRepo(),
        userId: 'u-1',
      ),
      act: (cubit) => cubit.loadAll(),
      verify: (cubit) {
        expect(cubit.state.overview, isA<AsyncSuccess<StudentAcademicOverviewDto>>());
        expect(cubit.state.attendance.valueOrNull?.data.percentage, 80);
        expect(cubit.state.results.valueOrNull?.single.letterGrade, 'A+');
      },
    );
  });

  group('StudentResultsCubit', () {
    test('infers BSc vs Diploma Textile vs Diploma Engineering curricula', () async {
      final modules = _FakeModulesRepo();
      final dio = Dio();
      final bsc = StudentResultsCubit(
        modulesRepository: modules,
        dio: dio,
        departmentHint: 'BSc in Engineering (CSE)',
      );
      final textile = StudentResultsCubit(
        modulesRepository: modules,
        dio: dio,
        departmentHint: 'Diploma in Textile',
      );
      final diploma = StudentResultsCubit(
        modulesRepository: modules,
        dio: dio,
        departmentHint: 'Computer Science & Technology',
      );

      expect(bsc.state.curriculum, 'bsc_in_engineering');
      expect(textile.state.curriculum, 'diploma_in_textile');
      expect(diploma.state.curriculum, 'diploma_in_engineering');

      await bsc.close();
      await textile.close();
      await diploma.close();
    });
  });
}
