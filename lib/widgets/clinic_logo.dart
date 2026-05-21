import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ClinicLogo extends StatefulWidget {
  const ClinicLogo({
    super.key,
    required this.size,
    this.compact = false,
    this.animated = false,
    this.imagePath,
  });

  final double size;
  final bool compact;
  final bool animated;
  final String? imagePath;

  @override
  State<ClinicLogo> createState() => _ClinicLogoState();
}

class _ClinicLogoState extends State<ClinicLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    if (widget.animated) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant ClinicLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animated == oldWidget.animated) return;
    if (widget.animated) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final radius = widget.compact ? size * 0.24 : size * 0.28;

    final imageWidget = widget.imagePath != null && widget.imagePath!.isNotEmpty
        ? Image.file(
            File(widget.imagePath!),
            width: size,
            height: size,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (context, error, stackTrace) {
              return _ClinicLogoFallback(size: size);
            },
          )
        : _ClinicLogoFallback(size: size);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white, width: size * 0.025),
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
          ClipRRect(
            borderRadius: BorderRadius.circular(radius * 0.9),
            child: imageWidget,
          ),
          if (widget.animated)
            ClipRRect(
              borderRadius: BorderRadius.circular(radius * 0.9),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) {
                  final travel = size * 1.75;
                  return Transform.translate(
                    offset: Offset(-travel + travel * 2 * _controller.value, 0),
                    child: Transform.rotate(
                      angle: -0.45,
                      child: Container(
                        width: size * 0.26,
                        height: size * 1.35,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0),
                              Colors.white.withValues(alpha: 0.62),
                              AppTheme.primaryLight.withValues(alpha: 0.28),
                              Colors.white.withValues(alpha: 0),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

@Deprecated('Use ClinicLogo for generic clinic branding.')
class DentalLogo extends ClinicLogo {
  const DentalLogo({
    super.key,
    required super.size,
    super.compact,
    super.animated,
    super.imagePath,
  });
}

class _ClinicLogoFallback extends StatelessWidget {
  const _ClinicLogoFallback({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryLight,
            Colors.white,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(
        Icons.local_hospital_rounded,
        color: AppTheme.primary,
        size: size * 0.48,
      ),
    );
  }
}
