import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class DentalLogo extends StatelessWidget {
  const DentalLogo({
    super.key,
    required this.size,
    this.compact = false,
  });

  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final radius = compact ? size * 0.26 : size * 0.3;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primary, AppTheme.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.26),
            blurRadius: size * 0.28,
            offset: Offset(0, size * 0.12),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: size * 0.15,
            top: size * 0.16,
            child: Container(
              width: size * 0.18,
              height: size * 0.18,
              decoration: BoxDecoration(
                color: AppTheme.coral,
                borderRadius: BorderRadius.circular(size * 0.08),
              ),
            ),
          ),
          CustomPaint(
            size: Size.square(size * (compact ? 0.54 : 0.58)),
            painter: const _ToothPainter(),
          ),
        ],
      ),
    );
  }
}

class _ToothPainter extends CustomPainter {
  const _ToothPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final path = Path()
      ..moveTo(w * 0.5, h * 0.08)
      ..cubicTo(w * 0.18, h * 0.02, w * 0.04, h * 0.24, w * 0.1, h * 0.48)
      ..cubicTo(w * 0.14, h * 0.66, w * 0.22, h * 0.83, w * 0.31, h * 0.93)
      ..cubicTo(w * 0.39, h * 1.02, w * 0.43, h * 0.78, w * 0.5, h * 0.72)
      ..cubicTo(w * 0.57, h * 0.78, w * 0.61, h * 1.02, w * 0.69, h * 0.93)
      ..cubicTo(w * 0.78, h * 0.83, w * 0.86, h * 0.66, w * 0.9, h * 0.48)
      ..cubicTo(w * 0.96, h * 0.24, w * 0.82, h * 0.02, w * 0.5, h * 0.08)
      ..close();

    canvas.drawPath(path, paint);

    final highlight = Paint()
      ..color = AppTheme.primaryLight.withValues(alpha: 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.055
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawArc(
      Rect.fromLTWH(w * 0.25, h * 0.2, w * 0.5, h * 0.26),
      3.35,
      2.05,
      false,
      highlight,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
