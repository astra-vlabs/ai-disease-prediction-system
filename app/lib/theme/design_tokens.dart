import 'package:flutter/material.dart';

/// Design tokens transcribed from DESIGN.md (Airbnb-inspired system).
/// Single source of truth for colour, radius and spacing across the app.
class AppColors {
  // Brand voltage
  static const primary = Color(0xFFFF385C); // Rausch
  static const primaryActive = Color(0xFFE00B41);
  static const primaryDisabled = Color(0xFFFFD1DA);

  // Ink / text (light)
  static const ink = Color(0xFF222222);
  static const body = Color(0xFF3F3F3F);
  static const muted = Color(0xFF6A6A6A);
  static const mutedSoft = Color(0xFF929292);

  // Hairlines
  static const hairline = Color(0xFFDDDDDD);
  static const hairlineSoft = Color(0xFFEBEBEB);
  static const borderStrong = Color(0xFFC1C1C1);

  // Surfaces (light)
  static const canvas = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF7F7F7);
  static const surfaceStrong = Color(0xFFF2F2F2);
  static const onPrimary = Color(0xFFFFFFFF);

  // Semantic
  static const error = Color(0xFFC13515);
  static const legalLink = Color(0xFF428BFF);

  // Clinical risk scale (derived — used for gauges & badges)
  static const riskLow = Color(0xFF1F9E6E);
  static const riskModerate = Color(0xFFE8963A);
  static const riskHigh = Color(0xFFE0122E);

  // Dark theme surfaces/text
  static const darkCanvas = Color(0xFF161616);
  static const darkSurface = Color(0xFF1F1F1F);
  static const darkSurfaceStrong = Color(0xFF2A2A2A);
  static const darkInk = Color(0xFFF7F7F7);
  static const darkBody = Color(0xFFD6D6D6);
  static const darkMuted = Color(0xFF9A9A9A);
  static const darkHairline = Color(0xFF333333);

  static Color riskColor(String level) {
    switch (level) {
      case 'high':
        return riskHigh;
      case 'moderate':
        return riskModerate;
      default:
        return riskLow;
    }
  }
}

/// Corner radii (DESIGN.md `rounded`).
class AppRadius {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 14.0;
  static const lg = 20.0;
  static const xl = 32.0;
  static const full = 9999.0;
}

/// 4px-base spacing scale (DESIGN.md `spacing`).
class AppSpacing {
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const base = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
  static const section = 64.0;
}

/// The single shadow tier from DESIGN.md (used on floated cards / menus).
const kCardShadow = [
  BoxShadow(color: Color(0x05000000), blurRadius: 0, spreadRadius: 1),
  BoxShadow(color: Color(0x0A000000), blurRadius: 6, offset: Offset(0, 2)),
  BoxShadow(color: Color(0x1A000000), blurRadius: 8, offset: Offset(0, 4)),
];
