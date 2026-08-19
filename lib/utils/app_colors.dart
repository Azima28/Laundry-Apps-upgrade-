import 'package:flutter/material.dart';

/// Single source of truth for all color tokens and design primitives across the Laundry POS application.
class AppColors {
  AppColors._();

  // --- Brand / Primary Palettes (Sapphire Cobalt & Enterprise Slate) ---
  static const Color primary = Color(0xFF0F52BA); // Sapphire Cobalt 600
  static const Color primaryDark = Color(0xFF0A3C8A); // Deep Cobalt 800
  static const Color primaryLight = Color(0xFF3B82F6); // Blue 500
  static const Color primaryBg = Color(0xFFEFF6FF); // Blue 50

  static const Color secondary = Color(0xFF00A86B); // Jade Emerald
  static const Color secondaryDark = Color(0xFF007A4D);
  static const Color secondaryBg = Color(0xFFECFDF5);

  static const Color accent = Color(0xFF6C5CE7); // Deep Iris
  static const Color accentBg = Color(0xFFF3F0FF);

  // --- Semantic State Palettes ---
  // Success / Lunas / Ready / Completed
  static const Color success = Color(0xFF10B981); // Emerald 500
  static const Color successDark = Color(0xFF047857); // Emerald 700
  static const Color successBg = Color(0xFFECFDF5); // Emerald 50

  // Warning / DP / Gosok / Processing / Amber
  static const Color warning = Color(0xFFF59E0B); // Amber 500
  static const Color warningDark = Color(0xFFB45309); // Amber 700
  static const Color warningBg = Color(0xFFFFFBEB); // Amber 50

  // Danger / Belum Bayar / Hutang / Error / Alert
  static const Color danger = Color(0xFFEF4444); // Red 500
  static const Color dangerDark = Color(0xFFB91C1C); // Red 700
  static const Color dangerBg = Color(0xFFFEF2F2); // Red 50

  // Info / Mesin / Kiloan / Sky
  static const Color info = Color(0xFF0284C7); // Sky 600
  static const Color infoDark = Color(0xFF0369A1); // Sky 700
  static const Color infoBg = Color(0xFFF0F9FF); // Sky 50

  // Telemetry Machine States
  static const Color machineIdle = Color(0xFF64748B); // Slate 500
  static const Color machineWashing = Color(0xFF0284C7); // Sky 600
  static const Color machineDrying = Color(0xFFEA580C); // Orange 600
  static const Color machineIroning = Color(0xFF7C3AED); // Purple 600
  static const Color machineComplete = Color(0xFF10B981); // Emerald 500
  static const Color machineError = Color(0xFFDC2626); // Red 600

  // --- Surfaces & Neutral Palettes ---
  static const Color background = Color(0xFFF4F6F9); // Light Canvas Ground
  static const Color surface = Colors.white;
  static const Color surfaceAlt = Color(0xFFF8FAFC); // Slate 50
  static const Color surfaceSubtle = Color(0xFFEDF2F7);
  static const Color darkSurface = Color(0xFF0F172A); // Slate 900
  static const Color darkSurfaceAlt = Color(0xFF1E293B); // Slate 800

  static const Color border = Color(0xFFE2E8F0); // Slate 200
  static const Color borderDark = Color(0xFFCBD5E1); // Slate 300
  static const Color borderFocus = Color(0xFF0F52BA);
  static const Color divider = Color(0xFFF1F5F9);

  // --- Text Palettes ---
  static const Color textPrimary = Color(0xFF0F172A); // Slate 900
  static const Color textSecondary = Color(0xFF475569); // Slate 600
  static const Color textMuted = Color(0xFF94A3B8); // Slate 400
  static const Color textInverse = Colors.white;
}

/// Standard Design Tokens for Spacing, Radius, and Desktop Elevation
abstract class AppGeometry {
  static const double space4 = 4.0;
  static const double space8 = 8.0;
  static const double space12 = 12.0;
  static const double space16 = 16.0;
  static const double space20 = 20.0;
  static const double space24 = 24.0;
  static const double space32 = 32.0;

  static const double radiusSmall = 6.0;
  static const double radiusMedium = 10.0;
  static const double radiusLarge = 14.0;
  static const double radiusFull = 999.0;

  static const List<BoxShadow> elevationLow = [
    BoxShadow(
      color: Color(0x08000000),
      offset: Offset(0, 1),
      blurRadius: 3,
    ),
  ];

  static const List<BoxShadow> elevationMedium = [
    BoxShadow(
      color: Color(0x0F000000),
      offset: Offset(0, 4),
      blurRadius: 10,
    ),
    BoxShadow(
      color: Color(0x05000000),
      offset: Offset(0, 1),
      blurRadius: 3,
    ),
  ];
}
