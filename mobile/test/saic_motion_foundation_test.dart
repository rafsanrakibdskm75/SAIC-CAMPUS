import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/app/theme/saic_tokens.dart';
import 'package:saic_campus/core/motion/saic_motion_widgets.dart';
import 'package:saic_campus/core/motion/saic_vector_scene.dart';
import 'package:saic_campus/core/widgets/saic_app_bar.dart';

void main() {
  setUp(() {
    SaicScrollMotion.reset();
    SaicScrollMotion.setScope('test-default', initialProgress: 0);
  });

  group('SaicVectorPose', () {
    test('lerp interpolates cleanly at t=0, t=0.5, and t=1', () {
      const a = SaicVectorPose.loginHero;
      const b = SaicVectorPose.portalExpanded;

      expect(SaicVectorPose.lerp(a, b, 0.0), a);
      expect(SaicVectorPose.lerp(a, b, 1.0), b);

      final mid = SaicVectorPose.lerp(a, b, 0.5);
      expect(mid.bottomRadius, closeTo((a.bottomRadius + b.bottomRadius) / 2, 0.001));
      expect(mid.overlapDepth, closeTo((a.overlapDepth + b.overlapDepth) / 2, 0.001));
      expect(mid.haloRadius, closeTo((a.haloRadius + b.haloRadius) / 2, 0.001));
      expect(mid.primaryNode.dx, closeTo((a.primaryNode.dx + b.primaryNode.dx) / 2, 0.001));
      expect(mid.secondaryNode.dy, closeTo((a.secondaryNode.dy + b.secondaryNode.dy) / 2, 0.001));
    });

    test('lerp clamps out-of-range t values', () {
      expect(
        SaicVectorPose.lerp(SaicVectorPose.splash, SaicVectorPose.loginHero, -0.5),
        SaicVectorPose.splash,
      );
      expect(
        SaicVectorPose.lerp(SaicVectorPose.splash, SaicVectorPose.loginHero, 1.8),
        SaicVectorPose.loginHero,
      );
    });
  });

  group('SaicScrollMotion scoping', () {
    test('setScope isolates scroll progress per tab/route', () {
      SaicScrollMotion.setScope('tab-0', initialProgress: 0);
      SaicScrollMotion.syncPixels(180);
      expect(SaicScrollMotion.progress.value, closeTo(1.0, 0.001));

      SaicScrollMotion.setScope('tab-1');
      expect(SaicScrollMotion.progress.value, 0.0);

      SaicScrollMotion.syncPixels(90);
      expect(SaicScrollMotion.progress.value, closeTo(0.5, 0.001));

      SaicScrollMotion.setScope('tab-0');
      expect(SaicScrollMotion.progress.value, closeTo(1.0, 0.001));
    });
  });

  group('SaicMotion & motion widgets', () {
    testWidgets('SaicMotion.duration respects reduced motion', (tester) async {
      late Duration normalDuration;
      late Duration reducedDuration;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: Builder(
            builder: (context) {
              normalDuration = SaicMotion.duration(context, SaicMotion.cinematic);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(normalDuration, SaicMotion.cinematic);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              reducedDuration = SaicMotion.duration(context, SaicMotion.cinematic);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(reducedDuration, Duration.zero);
    });

    testWidgets('SaicStaggeredEntrance animates within cap and settles cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SaicTheme.light(),
          home: const Scaffold(
            body: Column(
              children: [
                SaicStaggeredEntrance(index: 0, child: Text('First')),
                SaicStaggeredEntrance(index: 2, child: Text('Third')),
                SaicStaggeredEntrance(index: 9, child: Text('Uncapped')),
              ],
            ),
          ),
        ),
      );

      // Item beyond maxAnimatedIndex renders immediately without Opacity wrapper.
      expect(
        find.ancestor(
          of: find.text('Uncapped'),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );

      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Third'), findsOneWidget);
      expect(find.text('Uncapped'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SaicVectorCanopy paints in both light and dark themes', (
      tester,
    ) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: SaicTheme.light(),
            darkTheme: SaicTheme.dark(),
            themeMode: mode,
            home: const Scaffold(
              body: SizedBox(
                height: 220,
                width: 400,
                child: SaicVectorCanopy(
                  pose: SaicVectorPose.loginHero,
                  showSurfaceNotch: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SaicVectorCanopy), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
      'SaicPressable, SaicAnimatedProgressBar, SaicAnimatedBadge, and SaicTabTransition settle cleanly',
      (tester) async {
        var tapped = false;
        var tabIndex = 0;
        var badgeCount = 1;

        await tester.pumpWidget(
          MaterialApp(
            theme: SaicTheme.light(),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                body: Column(
                  children: [
                    SaicPressable(
                      child: InkWell(
                        onTap: () => setState(() {
                          tapped = true;
                          tabIndex = 1;
                          badgeCount = 3;
                        }),
                        child: const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Tap me'),
                        ),
                      ),
                    ),
                    const SaicAnimatedProgressBar(value: 0.72),
                    SaicAnimatedBadge(
                      count: badgeCount,
                      child: const Icon(Icons.notifications_outlined),
                    ),
                    Expanded(
                      child: SaicTabTransition(
                        currentIndex: tabIndex,
                        child: IndexedStack(
                          index: tabIndex,
                          children: const [
                            Center(child: Text('Tab 0')),
                            Center(child: Text('Tab 1')),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        await tester.tap(find.text('Tap me'));
        await tester.pumpAndSettle();

        expect(tapped, isTrue);
        expect(find.text('3'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
