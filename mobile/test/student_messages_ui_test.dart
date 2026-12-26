import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/features/messages/data/messages_repository.dart';
import 'package:saic_campus/features/messages/presentation/messages_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

class _FailOnceMessages extends MessagesRepository {
  _FailOnceMessages() : super(Dio());

  int attempts = 0;

  @override
  Future<List<MessageContactDto>> fetchContacts({String query = ''}) async =>
      const [
        MessageContactDto(
          userId: 'teacher',
          fullName: 'Teacher Example',
          email: '',
          role: 'TEACHER',
          uniqueId: '',
          subtitle: 'Teacher',
          unreadCount: 1,
        ),
      ];

  @override
  Future<List<CampusMessageDto>> fetchThread(String peerUserId) async => [];

  @override
  Future<CampusMessageDto> sendMessage({
    required String recipientUserId,
    required String body,
  }) async {
    attempts++;
    if (attempts == 1) throw Exception('Offline');
    return CampusMessageDto(
      id: '1',
      senderUserId: 'me',
      recipientUserId: recipientUserId,
      isMine: true,
      body: body,
      createdAt: '',
    );
  }
}

void main() {
  testWidgets('Send failure is visible and retry preserves the draft', (
    tester,
  ) async {
    final repo = _FailOnceMessages();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      SaicAppScope(
        database: db,
        messagesRepository: repo,
        hydratePreferences: false,
        autoCheckAppGate: false,
        autoRestoreAuth: false,
        child: const MaterialApp(
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: MessagesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teacher Example'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hello teacher');
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teacher Example'));
    await tester.pumpAndSettle();
    expect(find.text('Hello teacher'), findsOneWidget);
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Message could not be sent'), findsOneWidget);
    expect(find.text('Hello teacher'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repo.attempts, 2);
    expect(find.textContaining('Message could not be sent'), findsNothing);
    expect(find.text('Hello teacher'), findsOneWidget);
  });

  for (final width in [360.0, 900.0]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final locale in [const Locale('en'), const Locale('bn')]) {
        testWidgets('Messages at ${width}px, $mode, $locale, 200%', (
          tester,
        ) async {
          await tester.binding.setSurfaceSize(Size(width, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final db = AppDatabase(NativeDatabase.memory());
          addTearDown(db.close);
          await tester.pumpWidget(
            SaicAppScope(
              database: db,
              messagesRepository: _FailOnceMessages(),
              hydratePreferences: false,
              autoCheckAppGate: false,
              autoRestoreAuth: false,
              child: MaterialApp(
                theme: ThemeData.light(),
                darkTheme: ThemeData.dark(),
                themeMode: mode,
                locale: locale,
                localizationsDelegates: const [
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2)),
                  child: child!,
                ),
                home: const MessagesScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Teacher Example'));
          await tester.pumpAndSettle();
          expect(find.byType(TextField), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
