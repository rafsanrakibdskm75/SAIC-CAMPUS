import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/app/theme/saic_theme.dart';
import 'package:saic_campus/app/theme/saic_tokens.dart';
import 'package:saic_campus/core/widgets/saic_app_bar.dart';

Widget _layeredPage({
  required bool disableAnimations,
  required Brightness brightness,
  String title = 'Routine and weekly class schedule',
}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: MaterialApp(
      theme: SaicTheme.light(),
      darkTheme: SaicTheme.dark(),
      themeMode: brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      home: NotificationListener<ScrollNotification>(
        onNotification: SaicScrollMotion.handle,
        child: Scaffold(
          appBar: SaicPageAppBar(title: Text(title)),
          body: const SaicLayeredBody(
            child: SingleChildScrollView(
              child: SizedBox(
                height: 1200,
                child: Center(child: Text('Scrollable page content')),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => SaicScrollMotion.progress.value = 0);

  test('light and dark themes use the shared brand palette', () {
    final light = SaicTheme.light().colorScheme;
    final dark = SaicTheme.dark().colorScheme;

    expect(light.primary, SaicPalette.brandGreen);
    expect(light.secondary, SaicPalette.brandOrange);
    expect(light.surface, SaicSurfaceColors.lightContent);
    expect(dark.primary, SaicPalette.darkBlue);
    expect(dark.secondary, SaicPalette.darkAmber);
    expect(dark.surface, SaicSurfaceColors.darkContent);
    expect(SaicSurfaceColors.darkPage, const Color(0xFF101318));
  });

  testWidgets('semantic warning and success colors adapt to dark mode', (
    tester,
  ) async {
    late SaicToneColors warning;
    late SaicToneColors success;

    await tester.pumpWidget(
      MaterialApp(
        theme: SaicTheme.light(),
        home: Builder(
          builder: (context) {
            warning = SaicSemanticColors.resolve(context, SaicTone.warning);
            success = SaicSemanticColors.resolve(context, SaicTone.success);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    expect(warning.foreground, const Color(0xFF894516));
    expect(success.foreground, const Color(0xFF246139));

    await tester.pumpWidget(
      MaterialApp(
        theme: SaicTheme.light(),
        darkTheme: SaicTheme.dark(),
        themeMode: ThemeMode.dark,
        home: Builder(
          builder: (context) {
            warning = SaicSemanticColors.resolve(context, SaicTone.warning);
            success = SaicSemanticColors.resolve(context, SaicTone.success);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(warning.foreground, const Color(0xFFFFBF7C));
    expect(success.foreground, const Color(0xFF8BD3A3));
  });

  testWidgets(
    'SafeArea and RefreshIndicator keep a full-height list viewport',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SaicTheme.light(),
          home: Scaffold(
            appBar: const SaicPageAppBar(title: Text('Dashboard')),
            body: SaicLayeredBody(
              child: SafeArea(
                child: RefreshIndicator(
                  onRefresh: () async {},
                  child: ListView(
                    children: const [Text('Dashboard list content')],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(ListView)).height, greaterThan(0));
      expect(find.text('Dashboard list content'), findsOneWidget);
    },
  );

  testWidgets('content surface physically overlaps the compact header', (
    tester,
  ) async {
    await tester.pumpWidget(
      _layeredPage(disableAnimations: false, brightness: Brightness.light),
    );
    await tester.pumpAndSettle();

    final headerBottom = tester.getRect(find.byType(AppBar)).bottom;
    final contentTop = tester
        .getRect(find.byKey(const ValueKey<String>('saic-layered-surface')))
        .top;
    expect(contentTop, lessThan(headerBottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('surface and vector header move upward with page scroll', (
    tester,
  ) async {
    await tester.pumpWidget(
      _layeredPage(disableAnimations: false, brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    final surface = find.byKey(const ValueKey<String>('saic-layered-surface'));
    final initialTop = tester.getTopLeft(surface).dy;
    final scrollableText = find.text('Scrollable page content');
    final initialContentTop = tester.getTopLeft(scrollableText).dy;

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();

    expect(SaicScrollMotion.progress.value, greaterThan(0));
    expect(tester.getTopLeft(surface).dy, lessThan(initialTop));
    expect(tester.getTopLeft(scrollableText).dy, lessThan(initialContentTop));
  });

  testWidgets('reduced motion keeps the overlap geometry stationary', (
    tester,
  ) async {
    await tester.pumpWidget(
      _layeredPage(disableAnimations: true, brightness: Brightness.dark),
    );
    await tester.pumpAndSettle();
    final surface = find.byKey(const ValueKey<String>('saic-layered-surface'));
    final initialTop = tester.getTopLeft(surface).dy;

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();

    expect(SaicScrollMotion.progress.value, 0);
    expect(tester.getTopLeft(surface).dy, initialTop);
    expect(tester.takeException(), isNull);
  });
}
