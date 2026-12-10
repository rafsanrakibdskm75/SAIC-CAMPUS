import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/core/config/app_config.dart';
import 'package:saic_campus/core/network/dio_client.dart';
import 'package:saic_campus/features/authentication/presentation/login_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  group('AppConfig.apiBaseUrl', () {
    test('defaults to production API URL on iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(AppConfig.apiBaseUrl, 'https://simtcampus.freehosting.dev/api/v1');
    });

    test('defaults to production API URL on Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(AppConfig.apiBaseUrl, 'https://simtcampus.freehosting.dev/api/v1');
    });
  });

  group('classifyDioException', () {
    final requestOptions = RequestOptions(path: '/health');

    test('preserves structured backend error message and code', () {
      final error = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.badResponse,
        response: Response<Map<String, dynamic>>(
          requestOptions: requestOptions,
          statusCode: 401,
          data: <String, dynamic>{
            'success': false,
            'error': <String, dynamic>{
              'code': 'INVALID_CREDENTIALS',
              'message': 'Invalid email or password',
            },
          },
        ),
      );

      final result = classifyDioException(error);
      expect(result.code, 'INVALID_CREDENTIALS');
      expect(result.message, 'Invalid email or password');
    });

    test('classifies connectionTimeout distinctly', () {
      final error = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.connectionTimeout,
      );

      final result = classifyDioException(error);
      expect(result.code, 'CONNECTION_TIMEOUT');
      expect(result.message, contains('timed out'));
    });

    test('classifies connectionError distinctly', () {
      final error = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.connectionError,
      );

      final result = classifyDioException(error);
      expect(result.code, 'CONNECTION_ERROR');
      expect(result.message, contains('network connectivity'));
    });
  });

  group('LoginScreen local demo hint', () {
    testWidgets(
      'shows demo hint only for the 3 demo emails without autofilling password',
      (tester) async {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              locale: Locale('en'),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: LoginScreen(),
            ),
          ),
        );

        expect(find.text('Local demo: any non-empty password'), findsNothing);

        final emailField = find.byType(TextField).first;
        final passwordField = find.byType(TextField).last;

        await tester.enterText(emailField, 'teacher@saic.local');
        await tester.pump();

        expect(find.text('Local demo: any non-empty password'), findsOneWidget);
        final pwWidget = tester.widget<TextField>(passwordField);
        expect(pwWidget.controller?.text, isEmpty);

        await tester.enterText(emailField, 'other@saic.local');
        await tester.pump();
        expect(find.text('Local demo: any non-empty password'), findsNothing);
      },
    );
  });

  group('LoginScreen local demo hint', () {
    testWidgets('shows demo hint only for the 3 demo emails without autofilling password', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            locale: Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: LoginScreen(),
          ),
        ),
      );

      expect(find.text('Local demo: any non-empty password'), findsNothing);

      final emailField = find.byType(TextField).first;
      final passwordField = find.byType(TextField).last;

      await tester.enterText(emailField, 'teacher@saic.local');
      await tester.pump();

      expect(find.text('Local demo: any non-empty password'), findsOneWidget);
      final pwWidget = tester.widget<TextField>(passwordField);
      expect(pwWidget.controller?.text, isEmpty);

      await tester.enterText(emailField, 'other@saic.local');
      await tester.pump();
      expect(find.text('Local demo: any non-empty password'), findsNothing);
    });
  });
}
