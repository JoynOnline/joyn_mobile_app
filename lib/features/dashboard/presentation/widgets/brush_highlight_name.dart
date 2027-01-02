// lib/features/dashboard/presentation/widgets/brush_highlight_name.dart

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// A name in a handwritten font on top of a light-blue brush stroke.
/// The stroke follows the width of [name]; long names are ellipsized.
class BrushHighlightName extends StatelessWidget {
  final String name;

  const BrushHighlightName({super.key, required this.name});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _BrushStrokePainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 13, 0),
        child: Text(
          name,
          style: GoogleFonts.kalam(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            height: 1.4,
            color: const Color(0xFF0F172A),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _BrushStrokePainter extends CustomPainter {
  const _BrushStrokePainter();

  // Each bristle line: left inset and right inset (px), vertical centre and
  // thickness (fraction of the height), colour. The uneven insets give the
  // ragged brush ends.
  static const _strokes = <(double, double, double, double, Color)>[
    (2.0, 9.0, 0.23, 0.26, Color(0xFFB5D9FF)),
    (0.0, 0.0, 0.40, 0.26, Color(0xFFB0D6FF)),
    (1.5, 0.0, 0.64, 0.26, Color(0xFFA9D2FF)),
    (3.0, 2.5, 0.82, 0.26, Color(0xFFB0D6FF)),
    (1.0, 7.0, 0.52, 0.16, Color(0xFFA9D2FF)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    // The stroke rises slightly to the right, as in a hand-drawn highlight.
    final tilt = h * 0.04;

    for (final (left, right, centre, thickness, color) in _strokes) {
      final strokeWidth = h * thickness;
      final startX = left + strokeWidth / 2;
      final endX = size.width - right - strokeWidth / 2;
      if (endX <= startX) continue;

      final y = h * centre;
      final span = endX - startX;
      final path = Path()
        ..moveTo(startX, y + tilt)
        ..cubicTo(
          startX + span * 0.35,
          y - tilt * 0.4,
          startX + span * 0.65,
          y + tilt * 0.6,
          endX,
          y - tilt,
        );

      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BrushStrokePainter oldDelegate) => false;
}
