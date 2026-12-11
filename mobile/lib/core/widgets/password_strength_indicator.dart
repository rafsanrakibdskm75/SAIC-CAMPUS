import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

class PasswordStrengthIndicator extends StatelessWidget {
  const PasswordStrengthIndicator({super.key, required this.controller});

  final TextEditingController controller;

  static int score(String pw) {
    if (pw.isEmpty) return -1;
    final len = pw.length;
    final hasLower = RegExp(r'[a-z]').hasMatch(pw);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(pw);
    final hasDigit = RegExp(r'\d').hasMatch(pw);
    final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(pw);
    final kinds = [
      hasLower,
      hasUpper,
      hasDigit,
      hasSymbol,
    ].where((v) => v).length;

    if (len < 6 || (len < 8 && kinds <= 1)) return 0; // Too Weak
    if (len < 8 || kinds <= 1) return 1; // Weak
    if (len >= 12 && hasLower && hasUpper && hasDigit && hasSymbol) {
      return 4; // Ultra Strong
    }
    if ((len >= 10 && kinds >= 3) || (len >= 8 && kinds == 4)) {
      return 3; // Strong
    }
    return 2; // Medium
  }

  static const _labels = [
    'Too Weak',
    'Weak',
    'Medium',
    'Strong',
    'Ultra Strong',
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final idx = score(value.text);
        if (idx < 0) return const SizedBox.shrink();
        final color = SaicFeedbackColors.passwordStrength[idx];
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: List.generate(
                  5,
                  (i) => Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                      decoration: BoxDecoration(
                        color: i <= idx
                            ? color
                            : Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Strength: ${_labels[idx]}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
