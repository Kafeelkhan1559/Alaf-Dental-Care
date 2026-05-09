import 'package:flutter/material.dart';

/// Responsive breakpoints and scaling utilities.
class Responsive {
  Responsive._();

  // Breakpoints
  static const double _mobileMax = 600;
  static const double _tabletMax = 1024;

  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width < _mobileMax;

  static bool isTablet(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= _mobileMax && w < _tabletMax;
  }

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= _tabletMax;

  /// Horizontal page padding — grows with screen width.
  static double pagePadding(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 1400) return 200.0; // Cap for very large screens
    if (w >= _tabletMax) return w * 0.15; // Reduced from 0.28
    if (w >= _mobileMax) return w * 0.08; // Reduced from 0.12
    return 24.0;
  }

  /// Scale a value linearly between [min] and [max] based on screen width.
  /// [baseWidth] is the design reference width (375 = iPhone SE).
  static double scale(
    BuildContext context,
    double value, {
    double baseWidth = 375,
    double min = 0.85,
    double max = 1.4,
  }) {
    final w = MediaQuery.sizeOf(context).width;
    final factor = (w / baseWidth).clamp(min, max);
    return value * factor;
  }

  /// Scaled font size.
  static double fontSize(BuildContext context, double size) =>
      scale(context, size, min: 0.9, max: 1.35);

  /// Scaled spacing / icon size.
  static double size(BuildContext context, double value) =>
      scale(context, value, min: 0.88, max: 1.45);
}
