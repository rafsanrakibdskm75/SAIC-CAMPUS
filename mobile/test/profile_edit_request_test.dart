import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/core/network/dto/auth_dtos.dart';
import 'package:saic_campus/features/authentication/data/auth_repository.dart';
import 'package:saic_campus/features/profile/presentation/edit_profile_request_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _FakeAuthRepo implements AuthRepository {
  @override
  Future<AcademicCatalogDto> fetchAcademicCatalog() async =>
      const AcademicCatalogDto(
        programs: [AcademicNodeDto(id: 'prog-1', name: 'Diploma', code: 'DIP')],
        departments: [
          AcademicNodeDto(
            id: 'dept-1',
            name: 'Computer Science',
            code: 'CST',
            programId: 'prog-1',
          ),
        ],
        sessions: [
          AcademicNodeDto(
            id: 'sess-1',
            name: '2024-25',
            code: '24-25',
            programId: 'prog-1',
          ),
        ],
        terms: [],
        batches: [
          AcademicNodeDto(
            id: 'batch-1',
            name: 'Batch A',
            code: 'B1',
            departmentId: 'dept-1',
            sessionId: 'sess-1',
          ),
        ],
        sections: [
          AcademicNodeDto(
            id: 'sec-1',
            name: 'Section 1',
            code: 'S1',
            batchId: 'batch-1',
          ),
        ],
        branches: [
          AcademicNodeDto(id: 'br-1', name: 'Mirpur-14', code: 'M14'),
        ],
      );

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

  @override
  Future<VerificationStatusDto> fetchVerificationStatus() =>
      throw UnimplementedError();

  @override
  Future<UserSummaryDto> login({
    required String email,
    required String password,
    String? totpCode,
  }) => throw UnimplementedError();

  @override
  Future<void> logout() => throw UnimplementedError();

  @override
  Future<void> registerStudent(StudentRegistrationInput input) =>
      throw UnimplementedError();

  @override
  Future<UserSummaryDto?> restoreSession() => throw UnimplementedError();

  @override
  Future<VerificationStatusDto> resubmitVerification({
    String? studentIdNumber,
    Uint8List? collegeIdBytes,
    String? filename,
  }) => throw UnimplementedError();
}

void main() {
  testWidgets(
    'Student EditProfileRequestScreen loads fields and submits profile update request',
    (tester) async {
      Map<String, dynamic>? submittedPayload;
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'GET' &&
                options.path == '/auth/me/profile-update-request') {
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'ok': true,
                    'data': {
                      'roleType': 'STUDENT',
                      'currentProfile': {
                        'fullName': 'Rafi Ahmed',
                        'phone': '01700000001',
                        'bloodGroup': 'O+',
                        'dateOfBirth': '2004-05-10',
                        'address': 'Mirpur-14',
                        'bio': 'CST Student',
                        'studentIdNumber': '700123',
                        'guardianPhone': '01800000001',
                        'programId': 'prog-1',
                        'departmentId': 'dept-1',
                        'sessionId': 'sess-1',
                        'batchId': 'batch-1',
                        'sectionId': 'sec-1',
                        'branchId': 'br-1',
                      },
                      'pendingRequest': null,
                      'latestRequest': null,
                    },
                  },
                ),
              );
              return;
            }
            if (options.method == 'POST' &&
                options.path == '/auth/me/profile-update-request') {
              submittedPayload = Map<String, dynamic>.from(
                options.data as Map,
              );
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'ok': true,
                    'data': {
                      'message':
                          'Profile update submitted for admin review.',
                    },
                  },
                ),
              );
              return;
            }
            handler.next(options);
          },
        ),
      );

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<Dio>.value(value: dio),
            RepositoryProvider<AuthRepository>.value(value: _FakeAuthRepo()),
          ],
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const EditProfileRequestScreen(isTeacher: false),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Full Profile'), findsOneWidget);
      expect(find.text('Personal Information'), findsOneWidget);
      expect(find.text('Rafi Ahmed'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full Name *'),
        'Rafi Ahmed Updated',
      );
      await tester.scrollUntilVisible(
        find.text('Academic Information'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Academic Information'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Submit for Admin Approval'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Submit for Admin Approval'));
      await tester.pumpAndSettle();

      expect(submittedPayload, isNotNull);
      expect(submittedPayload!['fullName'], 'Rafi Ahmed Updated');
      expect(submittedPayload!['studentIdNumber'], '700123');
    },
  );

  testWidgets(
    'Teacher EditProfileRequestScreen displays pending banner and cancels request',
    (tester) async {
      String? deletedPath;
      final dio = Dio(BaseOptions(baseUrl: 'https://test.local/api/v1'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'GET' &&
                options.path == '/auth/me/profile-update-request') {
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'ok': true,
                    'data': {
                      'roleType': 'TEACHER',
                      'currentProfile': {
                        'fullName': 'Md. Hasan',
                        'phone': '01711111111',
                        'designation': 'Lecturer',
                        'qualification': 'BSc in CSE',
                        'employeeCode': 'EMP-10',
                        'departmentId': 'dept-1',
                        'branchId': 'br-1',
                      },
                      'pendingRequest': {
                        'id': 'req-teacher-1',
                        'status': 'PENDING',
                        'reason': 'Promotion update',
                        'requestedChanges': {'designation': 'Senior Lecturer'},
                        'diff': [
                          {
                            'field': 'designation',
                            'label': 'Designation',
                            'oldValue': 'Lecturer',
                            'newValue': 'Senior Lecturer',
                          },
                        ],
                      },
                      'latestRequest': null,
                    },
                  },
                ),
              );
              return;
            }
            if (options.method == 'DELETE') {
              deletedPath = options.path;
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {'ok': true, 'data': {'cancelled': true}},
                ),
              );
              return;
            }
            handler.next(options);
          },
        ),
      );

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<Dio>.value(value: dio),
            RepositoryProvider<AuthRepository>.value(value: _FakeAuthRepo()),
          ],
          child: MaterialApp(
            theme: SaicTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const EditProfileRequestScreen(isTeacher: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pending Admin Review'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Faculty & Official Information'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Faculty & Official Information'), findsOneWidget);
      expect(find.text('Senior Lecturer'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel Request'));
      await tester.pumpAndSettle();

      expect(deletedPath, '/auth/me/profile-update-request/req-teacher-1');
    },
  );
}
