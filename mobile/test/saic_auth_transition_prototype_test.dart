import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/app/theme/saic_tokens.dart';
import 'package:saic_campus/core/motion/saic_route_transitions.dart';

class _PrototypeAuth extends ChangeNotifier {
  String? _role; // null = logged out, 'student', 'teacher'

  String? get role => _role;

  void login(String role) {
    _role = role;
    notifyListeners();
  }

  void logout() {
    _role = null;
    notifyListeners();
  }
}

GoRouter _buildPrototypeRouter(_PrototypeAuth auth) {
  return GoRouter(
    initialLocation: '/login',
    refreshListenable: auth,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (auth.role == null) {
        return loc == '/login' ? null : '/login';
      }
      if (auth.role == 'teacher') {
        return loc.startsWith('/teacher') ? null : '/teacher';
      }
      return loc.startsWith('/student') ? null : '/student';
    },
    routes: [
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) => SaicRouteTransitions.canopyMorph(
          state: state,
          from: SaicCanopyOrigin.portal,
          to: SaicCanopyOrigin.login,
          duration: const Duration(milliseconds: 400),
          child: const Scaffold(body: Center(child: Text('Prototype Login'))),
        ),
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, navigationShell) =>
            SaicRouteTransitions.canopyMorph(
              state: state,
              from: SaicCanopyOrigin.login,
              to: SaicCanopyOrigin.portal,
              child: Scaffold(body: navigationShell),
            ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/student',
                builder: (context, state) =>
                    const Center(child: Text('Prototype Student Home')),
              ),
            ],
          ),
        ],
      ),
      StatefulShellRoute.indexedStack(
        pageBuilder: (context, state, navigationShell) =>
            SaicRouteTransitions.canopyMorph(
              state: state,
              from: SaicCanopyOrigin.login,
              to: SaicCanopyOrigin.portal,
              child: Scaffold(body: navigationShell),
            ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/teacher',
                builder: (context, state) =>
                    const Center(child: Text('Prototype Teacher Home')),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

void main() {
  for (final role in ['student', 'teacher']) {
    testWidgets(
      'GoRouter redirect from /login into $role StatefulShellRoute animates canopy height mid-transition',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final auth = _PrototypeAuth();
        addTearDown(auth.dispose);
        final router = _buildPrototypeRouter(auth);
        addTearDown(router.dispose);

        await tester.pumpWidget(
          MaterialApp.router(
            theme: SaicTheme.light(),
            routerConfig: router,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Prototype Login'), findsOneWidget);

        // Trigger auth redirect -> StatefulShellRoute
        auth.login(role);
        await tester.pump(); // start transition frame 0
        await tester.pump(const Duration(milliseconds: 130)); // ~t=0.25

        final canopyFinder = find.byKey(SaicRouteTransitions.morphCanopyKey);
        expect(
          canopyFinder,
          findsOneWidget,
          reason: 'Morphing vector canopy must be visible at t≈0.25 during redirect',
        );
        final heightAt25 = tester.getSize(canopyFinder).height;

        await tester.pump(const Duration(milliseconds: 240)); // ~t=0.71
        expect(
          canopyFinder,
          findsOneWidget,
          reason: 'Morphing vector canopy must still be visible at t≈0.71',
        );
        final heightAt71 = tester.getSize(canopyFinder).height;

        // Canopy must physically contract from Login hero (~310dp) toward Portal header (148dp).
        expect(heightAt71, lessThan(heightAt25));
        expect(heightAt71, greaterThan(SaicLayout.dashboardHeader - 1));

        await tester.pumpAndSettle();
        expect(canopyFinder, findsNothing);
        expect(
          find.text(
            role == 'student'
                ? 'Prototype Student Home'
                : 'Prototype Teacher Home',
          ),
          findsOneWidget,
        );

        // Now verify reverse (Logout) expands canopy back toward Login hero.
        auth.logout();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100)); // ~t=0.25
        expect(canopyFinder, findsOneWidget);
        final logoutHeightAt25 = tester.getSize(canopyFinder).height;

        await tester.pump(const Duration(milliseconds: 180)); // ~t=0.70
        expect(canopyFinder, findsOneWidget);
        final logoutHeightAt70 = tester.getSize(canopyFinder).height;
        expect(logoutHeightAt70, greaterThan(logoutHeightAt25));

        await tester.pumpAndSettle();
        expect(canopyFinder, findsNothing);
        expect(find.text('Prototype Login'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
