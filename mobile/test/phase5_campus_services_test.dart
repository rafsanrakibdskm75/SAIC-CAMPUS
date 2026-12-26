import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/network/dto/notification_dtos.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/campus_services/data/campus_services_dtos.dart';
import 'package:saic_campus/features/campus_services/data/campus_services_repository.dart';
import 'package:saic_campus/features/campus_services/presentation/student_fees_screen.dart';
import 'package:saic_campus/features/campus_services/presentation/student_library_screen.dart';
import 'package:saic_campus/features/campus_services/presentation/student_requests_screen.dart';
import 'package:saic_campus/features/campus_services/presentation/student_transport_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.handler);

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

class _FakeCampusServicesRepo implements CampusServicesRepository {
  bool failFees = false;
  bool cachedFees = false;
  String lastLibrarySearch = '';
  String? submittedLeaveReason;
  String? cancelledLeaveId;
  final List<StudentLeaveRequestDto> _leaves = [
    const StudentLeaveRequestDto(
      id: 'lv-1',
      leaveType: 'SICK',
      fromDate: '2026-12-27',
      toDate: '2026-12-28',
      reason: 'High fever',
      status: 'PENDING',
      createdAt: '2026-12-26T04:00:00Z',
    ),
  ];

  @override
  Future<StudentFeesResponseDto> fetchStudentFees({
    required String userId,
  }) async {
    if (failFees) throw const AuthFailure('Fees service temporarily unavailable');
    return StudentFeesResponseDto(
      isFromCache: cachedFees,
      summary: const FeeSummaryDto(
        totalBilled: 12000,
        totalPaid: 8000,
        totalDue: 4000,
        unpaidCount: 1,
      ),
      invoices: const [
        StudentInvoiceDto(
          id: 'inv-1',
          invoiceNumber: 'INV-2026-001',
          title: 'Fall 2026 Tuition',
          totalAmount: 12000,
          netAmount: 12000,
          paidAmount: 8000,
          dueAmount: 4000,
          status: 'PARTIAL',
          dueDate: '2026-12-31',
          createdAt: '2026-12-01T00:00:00Z',
          items: [
            InvoiceItemDto(
              id: 'it-1',
              description: 'Semester Tuition Fee',
              amount: 12000,
            ),
          ],
          payments: [
            PaymentReceiptDto(
              id: 'p-1',
              receiptNumber: 'RCPT-101',
              amount: 8000,
              method: 'BKASH',
              status: 'VERIFIED',
              createdAt: '2026-12-10T00:00:00Z',
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<StudentLibraryResponseDto> fetchStudentLibrary({
    required String userId,
    String search = '',
  }) async {
    lastLibrarySearch = search;
    return const StudentLibraryResponseDto(
      summary: LibrarySummaryDto(
        activeLoans: 1,
        overdueCount: 1,
        returnedCount: 2,
        totalFine: 50,
      ),
      loans: [
        LibraryLoanDto(
          id: 'ln-1',
          bookId: 'bk-1',
          title: 'Clean Architecture',
          author: 'Robert C. Martin',
          issuedAt: '2026-11-01',
          dueDate: '2026-11-15',
          fineAmount: 50,
          status: 'ISSUED',
          isOverdue: true,
        ),
      ],
      catalog: [
        LibraryBookDto(
          id: 'bk-2',
          title: 'Operating System Concepts',
          author: 'Silberschatz',
          categoryName: 'Computer Science',
          totalCopies: 5,
          availableCopies: 3,
        ),
      ],
    );
  }

  @override
  Future<StudentTransportResponseDto> fetchStudentTransport({
    required String userId,
  }) async => const StudentTransportResponseDto(
    assignment: TransportAssignmentDto(
      id: 'ta-1',
      routeId: 'rt-1',
      routeName: 'Route A — Mirpur 10 to Campus',
      monthlyFee: 1500,
      vehicleName: 'Campus Bus 01',
      registrationNumber: 'DHAKA-METRO-1122',
      driverName: 'Kamal Uddin',
      driverPhone: '01700000001',
      pickupPointName: 'Mirpur 10 Circle',
      pickupTime: '07:30 AM',
    ),
    routes: [
      TransportRouteDto(
        id: 'rt-1',
        name: 'Route A — Mirpur 10 to Campus',
        monthlyFee: 1500,
        vehicleName: 'Campus Bus 01',
        driverName: 'Kamal Uddin',
        pickupPoints: [
          PickupPointDto(
            id: 'pp-1',
            name: 'Mirpur 10 Circle',
            pickupTime: '07:30 AM',
          ),
        ],
      ),
    ],
  );

  @override
  Future<StudentRequestsResponseDto> fetchStudentRequests({
    required String userId,
  }) async => StudentRequestsResponseDto(
    leaveRequests: List<StudentLeaveRequestDto>.from(_leaves),
    attendanceCorrections: const [
      AttendanceCorrectionItemDto(
        id: 'ac-1',
        oldStatus: 'ABSENT',
        newStatus: 'PRESENT',
        reason: 'Biometric scanner lag',
        status: 'APPROVED',
        sessionDate: '2026-12-20',
        subjectCode: 'CST-201',
        subjectName: 'Data Structures',
        createdAt: '2026-12-21T00:00:00Z',
      ),
    ],
  );

  @override
  Future<StudentLeaveRequestDto> submitLeaveRequest({
    required String leaveType,
    required String fromDate,
    required String toDate,
    required String reason,
  }) async {
    submittedLeaveReason = reason;
    final created = StudentLeaveRequestDto(
      id: 'lv-new',
      leaveType: leaveType,
      fromDate: fromDate,
      toDate: toDate,
      reason: reason,
      status: 'PENDING',
      createdAt: '2026-12-26T05:00:00Z',
    );
    _leaves.insert(0, created);
    return created;
  }

  @override
  Future<void> cancelLeaveRequest(String leaveId) async {
    cancelledLeaveId = leaveId;
    _leaves.removeWhere((e) => e.id == leaveId);
  }
}

Widget _wrapScreen(
  Widget screen, {
  required AppDatabase db,
  required CampusServicesRepository repo,
  ThemeMode mode = ThemeMode.light,
  Locale locale = const Locale('en'),
  double textScale = 1.0,
}) {
  return SaicAppScope(
    database: db,
    campusServicesRepository: repo,
    hydratePreferences: false,
    autoCheckAppGate: false,
    autoRestoreAuth: false,
    child: MaterialApp(
      theme: SaicTheme.light(),
      darkTheme: SaicTheme.dark(),
      themeMode: mode,
      locale: locale,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: screen,
    ),
  );
}

void main() {
  group('Phase 5: ApiCampusServicesRepository Offline Cache & Isolation', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'caches fees response, falls back on connectionError, isolates users, never masks 401',
      () async {
        var offline = false;
        int? statusError;
        final dio = Dio(BaseOptions(baseUrl: 'http://localhost:3001/api/v1'))
          ..httpClientAdapter = _FakeHttpAdapter((options) async {
            if (statusError != null) {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: statusError,
                  data: <String, dynamic>{
                    'error': {'code': 'UNAUTHORIZED', 'message': 'Expired'},
                  },
                ),
              );
            }
            if (offline) {
              throw DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              );
            }
            return ResponseBody.fromString(
              jsonEncode(<String, dynamic>{
                'success': true,
                'data': {
                  'summary': {
                    'totalBilled': 5000,
                    'totalPaid': 5000,
                    'totalDue': 0,
                    'unpaidCount': 0,
                  },
                  'invoices': [
                    {
                      'id': 'inv-1',
                      'invoiceNumber': 'INV-01',
                      'title': 'Admission Fee',
                      'totalAmount': 5000,
                      'netAmount': 5000,
                      'paidAmount': 5000,
                      'dueAmount': 0,
                      'status': 'PAID',
                      'createdAt': '2026-12-01T00:00:00Z',
                    },
                  ],
                },
              }),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          });

        final repo = ApiCampusServicesRepository(dio, db);
        final fresh = await repo.fetchStudentFees(userId: 'stu-a');
        expect(fresh.isFromCache, isFalse);
        expect(fresh.invoices.single.title, 'Admission Fee');

        offline = true;
        final cached = await repo.fetchStudentFees(userId: 'stu-a');
        expect(cached.isFromCache, isTrue);
        expect(cached.invoices.single.invoiceNumber, 'INV-01');

        await expectLater(
          () => repo.fetchStudentFees(userId: 'stu-b'),
          throwsA(isA<AuthFailure>()),
        );

        offline = false;
        statusError = 401;
        await expectLater(
          () => repo.fetchStudentFees(userId: 'stu-a'),
          throwsA(isA<AuthFailure>()),
        );
      },
    );
  });

  group('Phase 5: Deep-Link Role Allowlist', () {
    test('allows student campus services routes for students only', () {
      for (final route in [
        '/student/fees',
        '/student/library',
        '/student/transport',
        '/student/requests',
      ]) {
        expect(isAllowedNotificationRoute(route, isTeacher: false), isTrue);
        expect(isAllowedNotificationRoute(route, isTeacher: true), isFalse);
      }
    });
  });

  group('Phase 5: Student Campus Services Widgets', () {
    testWidgets(
      'StudentFeesScreen renders summary, offline banner, filters, invoice breakdown, and Bangla dark 200%',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final repo = _FakeCampusServicesRepo()..cachedFees = true;

        await tester.pumpWidget(
          _wrapScreen(const StudentFeesScreen(), db: db, repo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Showing offline cached data'), findsOneWidget);
        expect(find.text('Fall 2026 Tuition'), findsOneWidget);
        await tester.tap(find.text('Fall 2026 Tuition'));
        await tester.pumpAndSettle();
        expect(find.text('Semester Tuition Fee'), findsOneWidget);
        expect(find.textContaining('RCPT-101'), findsOneWidget);

        // Error state & retry
        repo.failFees = true;
        await tester.pumpWidget(
          _wrapScreen(
            const StudentFeesScreen(key: ValueKey('err')),
            db: db,
            repo: repo,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Fees service temporarily unavailable'),
          findsOneWidget,
        );

        // Dark mode + Bangla + 200% text scale with zero overflow
        repo.failFees = false;
        await tester.pumpWidget(
          _wrapScreen(
            const StudentFeesScreen(key: ValueKey('bn-dark')),
            db: db,
            repo: repo,
            mode: ThemeMode.dark,
            locale: const Locale('bn'),
            textScale: 2.0,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'StudentLibraryScreen shows overdue loans and supports catalog search',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final repo = _FakeCampusServicesRepo();

        await tester.pumpWidget(
          _wrapScreen(const StudentLibraryScreen(), db: db, repo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('Clean Architecture'), findsOneWidget);
        expect(find.text('Overdue'), findsWidgets);

        await tester.tap(find.text('Book Catalog'));
        await tester.pumpAndSettle();
        expect(find.text('Operating System Concepts'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Operating');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        expect(repo.lastLibrarySearch, 'Operating');
      },
    );

    testWidgets(
      'StudentTransportScreen shows assigned route and expands campus routes',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final repo = _FakeCampusServicesRepo();

        await tester.pumpWidget(
          _wrapScreen(const StudentTransportScreen(), db: db, repo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('Route A — Mirpur 10 to Campus'), findsWidgets);
        expect(find.textContaining('Mirpur 10 Circle'), findsOneWidget);
        expect(find.textContaining('Kamal Uddin'), findsOneWidget);
      },
    );

    testWidgets(
      'StudentRequestsScreen submits leave, cancels pending leave, and shows corrections',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        final repo = _FakeCampusServicesRepo();

        await tester.pumpWidget(
          _wrapScreen(const StudentRequestsScreen(), db: db, repo: repo),
        );
        await tester.pumpAndSettle();

        expect(find.text('High fever'), findsOneWidget);

        // Submit new leave request
        await tester.tap(find.text('Apply for Leave'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Family wedding');
        await tester.tap(find.text('Submit Request'));
        await tester.pumpAndSettle();
        expect(repo.submittedLeaveReason, 'Family wedding');
        expect(find.text('Family wedding'), findsOneWidget);

        // Cancel a pending leave request
        await tester.tap(find.text('Cancel Request').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel Request').last);
        await tester.pumpAndSettle();
        expect(repo.cancelledLeaveId, isNotNull);

        // Attendance corrections tab
        await tester.tap(find.text('Attendance Corrections'));
        await tester.pumpAndSettle();
        expect(find.textContaining('CST-201'), findsOneWidget);
        expect(find.text('APPROVED'), findsOneWidget);
      },
    );
  });
}
