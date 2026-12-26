import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/core/bloc/saic_app_scope.dart';
import 'package:saic_campus/core/database/app_database.dart';
import 'package:saic_campus/core/motion/saic_route_transitions.dart';
import 'package:saic_campus/core/motion/saic_vector_scene.dart';
import 'package:saic_campus/core/widgets/role_shell_scaffold.dart';
import 'package:saic_campus/core/widgets/saic_app_bar.dart';
import 'package:saic_campus/features/authentication/presentation/login_screen.dart';
import 'package:saic_campus/features/authentication/presentation/splash_screen.dart';
import 'package:saic_campus/l10n/app_localizations.dart';

void main() {
  setUp(() {
    SaicScrollMotion.reset();
    SaicScrollMotion.setScope('motion-test', initialProgress: 0);
  });

  testWidgets(
    'Reduced motion bypasses canopy morph and layeredPush transitions immediately',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/a',
        routes: [
          GoRoute(
            path: '/a',
            pageBuilder: (context, state) => SaicRouteTransitions.canopyMorph(
              state: state,
              from: SaicCanopyOrigin.splash,
              to: SaicCanopyOrigin.login,
              child: Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => context.push('/b'),
                    child: const Text('Go B'),
                  ),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/b',
            pageBuilder: (context, state) => SaicRouteTransitions.layeredPush(
              state: state,
              child: const Scaffold(body: Center(child: Text('Screen B'))),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp.router(
            theme: SaicTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(SaicRouteTransitions.morphCanopyKey), findsNothing);
      await tester.tap(find.text('Go B'));
      await tester.pumpAndSettle();
      expect(find.text('Screen B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SplashScreen and LoginScreen render cleanly in Light/Dark and English/Bangla with no overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        for (final locale in const [Locale('en'), Locale('bn')]) {
          final db = AppDatabase(NativeDatabase.memory());
          addTearDown(db.close);
          await tester.pumpWidget(
            SaicAppScope(
              database: db,
              hydratePreferences: false,
              autoCheckAppGate: false,
              autoRestoreAuth: false,
              child: MaterialApp(
                theme: SaicTheme.light(),
                darkTheme: SaicTheme.dark(),
                themeMode: mode,
                locale: locale,
                supportedLocales: AppLocalizations.supportedLocales,
                localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
                  AppLocalizations.delegate,
                  ...GlobalMaterialLocalizations.delegates,
                ],
                home: const LoginScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(LoginScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }

      // Splash renders shared solid vector canopy in dark mode with zero overflow.
      await tester.pumpWidget(
        MaterialApp(
          theme: SaicTheme.light(),
          darkTheme: SaicTheme.dark(),
          themeMode: ThemeMode.dark,
          home: const SplashScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SaicVectorCanopy), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RoleShellScaffold preserves IndexedStack scroll positions and scopes SaicScrollMotion per tab',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/tab0',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) => RoleShellScaffold(
              navigationShell: navigationShell,
              destinations: const [
                RoleDestination(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home,
                  label: 'Home',
                ),
                RoleDestination(
                  icon: Icons.calendar_today_outlined,
                  selectedIcon: Icons.calendar_today,
                  label: 'Routine',
                ),
              ],
              glassNavigation: true,
            ),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/tab0',
                    builder: (context, state) => Scaffold(
                      appBar: const SaicPageAppBar(title: Text('Tab 0')),
                      body: SaicLayeredBody(
                        child: ListView.builder(
                          key: const PageStorageKey<String>('tab0-list'),
                          itemCount: 30,
                          itemBuilder: (_, i) =>
                              ListTile(title: Text('Home Item $i')),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/tab1',
                    builder: (context, state) => Scaffold(
                      appBar: const SaicPageAppBar(title: Text('Tab 1')),
                      body: SaicLayeredBody(
                        child: ListView.builder(
                          key: const PageStorageKey<String>('tab1-list'),
                          itemCount: 30,
                          itemBuilder: (_, i) =>
                              ListTile(title: Text('Routine Item $i')),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        NotificationListener<ScrollNotification>(
          onNotification: SaicScrollMotion.handle,
          child: MaterialApp.router(
            theme: SaicTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Solid floating dock must NOT use BackdropFilter blur.
      expect(find.byType(BackdropFilter), findsNothing);

      // Scroll Tab 0 downward
      await tester.drag(
        find.byKey(const PageStorageKey<String>('tab0-list')),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
      expect(SaicScrollMotion.progress.value, greaterThan(0));

      // Switch to Tab 1 -> scroll motion resets to Tab 1's unscrolled state (0.0)
      await tester.tap(find.text('Routine'));
      await tester.pumpAndSettle();
      expect(SaicScrollMotion.progress.value, closeTo(0.0, 0.01));

      // Switch back to Tab 0 -> scroll motion restores Tab 0's scrolled progress (> 0)
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(SaicScrollMotion.progress.value, greaterThan(0));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Nested layeredPush route isolates SaicScrollMotion from parent tab and restores parent scroll on pop',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) => RoleShellScaffold(
              navigationShell: navigationShell,
              destinations: const [
                RoleDestination(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home,
                  label: 'Home',
                ),
                RoleDestination(
                  icon: Icons.calendar_today_outlined,
                  selectedIcon: Icons.calendar_today,
                  label: 'Routine',
                ),
              ],
            ),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/home',
                    builder: (context, state) => Scaffold(
                      appBar: const SaicPageAppBar(title: Text('Home')),
                      body: SaicLayeredBody(
                        child: ListView(
                          key: const PageStorageKey<String>('home-list'),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: FilledButton(
                                onPressed: () => context.push('/home/nested'),
                                child: const Text('Open Nested'),
                              ),
                            ),
                            for (var i = 0; i < 30; i++)
                              ListTile(title: Text('Parent Item $i')),
                          ],
                        ),
                      ),
                    ),
                    routes: [
                      GoRoute(
                        path: 'nested',
                        pageBuilder: (context, state) =>
                            SaicRouteTransitions.layeredPush(
                              state: state,
                              child: Scaffold(
                                appBar: const SaicPageAppBar(
                                  title: Text('Nested'),
                                ),
                                body: SaicLayeredBody(
                                  child: ListView.builder(
                                    key: const PageStorageKey<String>(
                                      'nested-list',
                                    ),
                                    itemCount: 30,
                                    itemBuilder: (_, i) =>
                                        ListTile(title: Text('Nested Item $i')),
                                  ),
                                ),
                              ),
                            ),
                      ),
                    ],
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/routine',
                    builder: (context, state) =>
                        const Scaffold(body: Center(child: Text('Routine'))),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        NotificationListener<ScrollNotification>(
          onNotification: SaicScrollMotion.handle,
          child: MaterialApp.router(
            theme: SaicTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll parent Home tab partially so parent progress > 0.
      final homeList = find.byKey(const PageStorageKey<String>('home-list'));
      await tester.drag(homeList, const Offset(0, -120));
      await tester.pumpAndSettle();
      final parentProgressBeforePush = SaicScrollMotion.progress.value;
      expect(parentProgressBeforePush, greaterThan(0));
      final parentScrollOffsetBeforePush =
          tester.widget<ListView>(homeList).controller?.offset ??
          Scrollable.of(tester.element(find.text('Parent Item 0')))
              .position
              .pixels;

      // Push nested route -> nested route must start at progress 0.0, not parent's progress.
      router.push('/home/nested');
      await tester.pumpAndSettle();
      expect(find.text('Nested'), findsOneWidget);
      expect(SaicScrollMotion.progress.value, closeTo(0.0, 0.001));

      // Scroll nested route -> nested progress increases, parent remains untouched.
      await tester.drag(
        find.byKey(const PageStorageKey<String>('nested-list')),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
      expect(SaicScrollMotion.progress.value, greaterThan(0.5));

      // Pop back to parent Home -> parent progress and scroll position are restored.
      router.pop();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SaicPageAppBar),
          matching: find.text('Home'),
        ),
        findsOneWidget,
      );
      expect(
        SaicScrollMotion.progress.value,
        closeTo(parentProgressBeforePush, 0.001),
      );
      final parentScrollOffsetAfterPop = Scrollable.of(
        tester.element(find.text('Parent Item 0')),
      ).position.pixels;
      expect(
        parentScrollOffsetAfterPop,
        closeTo(parentScrollOffsetBeforePush, 0.1),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
