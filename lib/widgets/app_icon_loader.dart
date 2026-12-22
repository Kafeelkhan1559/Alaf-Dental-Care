import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

class AppIconLoader extends StatelessWidget {
  const AppIconLoader({
    super.key,
    this.size = 132,
    this.fullScreen = false,
  });

  final double size;
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    final loader = Center(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * 0.26),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.20),
              blurRadius: size * 0.18,
              offset: Offset(0, size * 0.08),
            ),
          ],
        ),
        child: Image.asset(
          'assets/icon/app_icon.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      ).animate(onPlay: (controller) => controller.repeat(reverse: true)).scale(
            begin: const Offset(0.98, 0.98),
            end: const Offset(1.02, 1.02),
            duration: 1100.ms,
            curve: Curves.easeInOut,
          ),
    );

    if (!fullScreen) return loader;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: AppIconLoader(size: size),
      ),
    );
  }
}
