import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/features/authentication/presentation/auth_form_widgets.dart';
import 'package:saic_campus/features/authentication/presentation/college_id_picker.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

void main() {
  testWidgets('Missing College ID explains the required attachment', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AuthFormLayout(
            child: AuthCollegeIdField(
              file: null,
              onPick: () {},
              showRequiredError: true,
            ),
          ),
        ),
      ),
    );
    expect(
      find.text('Attach a College ID image before submitting.'),
      findsOneWidget,
    );
  });

  testWidgets('Password visibility and busy submission remain accessible', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'example');
    addTearDown(controller.dispose);
    var submitted = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AuthFormLayout(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthPasswordField(controller: controller, label: 'Password'),
                AuthSubmitButton(
                  label: 'Submit',
                  busy: true,
                  onPressed: () => submitted = true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isTrue,
    );
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).obscureText,
      isFalse,
    );
    expect(controller.text, 'example');
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(submitted, isFalse);
  });

  testWidgets('Selected ID shows a preview and filename in Bangla', (
    tester,
  ) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/aX8AAAAASUVORK5CYII=',
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('bn'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AuthFormLayout(
            child: AuthCollegeIdField(
              file: PickedCollegeIdFile(bytes: png, filename: 'college.png'),
              onPick: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.textContaining('college.png'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
