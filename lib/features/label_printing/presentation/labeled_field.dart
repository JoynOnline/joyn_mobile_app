import 'package:flutter/material.dart';

import '../../../core/theme/joyn_colors.dart';
import '../../../core/theme/joyn_typography.dart';

/// A field with its label above it, as in the rest of the app.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: JoynTypography.bodyMedium.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: JoynColors.secondaryText,
            letterSpacing: 0.1,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}
