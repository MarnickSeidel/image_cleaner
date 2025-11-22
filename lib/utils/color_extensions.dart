import 'package:flutter/material.dart';

extension ColorOpacityX on Color {
  Color withAlphaFraction(double value) {
    final clamped = value.clamp(0.0, 1.0);
    return withAlpha((255 * clamped).round());
  }
}

