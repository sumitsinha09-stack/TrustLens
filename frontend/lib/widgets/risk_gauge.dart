import 'dart:math' as math;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/trustlens_theme.dart';

/// Animated circular Risk Gauge (e.g., "92% Danger" or "92/100 RISK").
class RiskGauge extends StatelessWidget {
  final double score; // 0.0 to 1.0
  final String riskLevel;
  final double size;
  final String? subtitle;
  final bool compact;

  const RiskGauge({
    super.key,
    required this.score,
    required this.riskLevel,
    this.size = 132,
    this.subtitle,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (score.clamp(0.0, 1.0) * 100).round();
    final color = TrustLensColors.forRisk(riskLevel);
    final label = subtitle ??
        (riskLevel == 'high'
            ? 'Danger'
            : riskLevel == 'medium'
                ? 'Caution'
                : 'Safe');

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: score.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (_, animatedVal, _) {
        return SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RiskRingPainter(
              progress: animatedVal,
              color: color,
              strokeWidth: compact ? 9 : 13,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    compact ? '$pct/100' : '$pct%',
                    style: GoogleFonts.fredoka(
                      fontSize: compact ? size * 0.22 : size * 0.26,
                      fontWeight: FontWeight.w600,
                      color: TrustLensColors.textLight,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    compact ? 'RISK' : label,
                    style: GoogleFonts.nunito(
                      fontSize: compact ? size * 0.13 : size * 0.125,
                      fontWeight: FontWeight.w800,
                      color: color,
                      letterSpacing: compact ? 0.8 : 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RiskRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  const _RiskRingPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RiskRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
