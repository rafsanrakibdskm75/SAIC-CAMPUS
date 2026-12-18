import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saic_campus/core/widgets/saic_cards.dart';
import 'package:saic_campus/core/widgets/saic_form_section.dart';
import 'package:saic_campus/core/widgets/saic_states.dart';
import 'package:saic_campus/app/theme/saic_tokens.dart';

void main() {
  for (final width in [320.0, 900.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('shared components at ${width}px and ${scale}x', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var tapped = false;
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SaicSectionHeader(
                      title: 'উপস্থিতির বিস্তারিত তথ্য',
                      actionLabel: 'সব দেখুন',
                      pillAction: true,
                      onAction: () => tapped = true,
                    ),
                    const SaicDetailHeading(
                      icon: Icons.book_outlined,
                      title: 'Academic subject and section details',
                      trailing: SaicStatusChip(
                        label: 'উপস্থিতি ৭৫%',
                        tone: SaicTone.success,
                      ),
                    ),
                    const SaicFormSection(
                      title: 'Submission',
                      child: SaicInlineFeedback(
                        message: 'Please attach a file',
                        tone: SaicTone.danger,
                      ),
                    ),
                    const SaicLoadingView(message: 'Loading'),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('সব দেখুন'));
        expect(tapped, isTrue);
        expect(find.text('Please attach a file'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
