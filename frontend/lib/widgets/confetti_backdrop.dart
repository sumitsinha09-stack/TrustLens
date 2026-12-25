import 'package:material_ui/material_ui.dart';

import '../theme/trustlens_theme.dart';

/// Deep twilight purple gradient with subtle playful confetti/star flecks.
class ConfettiBackdrop extends StatelessWidget {
  final Widget child;

  const ConfettiBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            TrustLensColors.bgTop,
            Color(0xFF261645),
            TrustLensColors.bgBottom,
          ],
        ),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _ConfettiPainter()),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final specks = <(double, double, double, Color, bool)>[
      (0.06, 0.14, 4, const Color(0x40F9D15B), true),
      (0.18, 0.08, 3, const Color(0x38EF6451), false),
      (0.32, 0.22, 3.5, const Color(0x35CBBCE8), true),
      (0.47, 0.07, 4, const Color(0x35F9D15B), false),
      (0.62, 0.16, 3, const Color(0x3534D399), true),
      (0.79, 0.10, 4.5, const Color(0x38EF6451), false),
      (0.92, 0.24, 3.5, const Color(0x38F9D15B), true),
      (0.09, 0.56, 3, const Color(0x30CBBCE8), false),
      (0.24, 0.78, 4, const Color(0x30F9D15B), true),
      (0.43, 0.90, 3.5, const Color(0x30EF6451), false),
      (0.58, 0.68, 3, const Color(0x2834D399), true),
      (0.76, 0.84, 4, const Color(0x30CBBCE8), false),
      (0.90, 0.62, 3.5, const Color(0x35F9D15B), true),
      (0.14, 0.91, 3, const Color(0x3534D399), false),
    ];

    for (final (fx, fy, r, color, isRect) in specks) {
      final paint = Paint()..color = color;
      final cx = size.width * fx;
      final cy = size.height * fy;
      if (isRect) {
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(fx * 3.1);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: r * 2.4, height: r),
            Radius.circular(r / 2),
          ),
          paint,
        );
        canvas.restore();
      } else {
        canvas.drawCircle(Offset(cx, cy), r, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
