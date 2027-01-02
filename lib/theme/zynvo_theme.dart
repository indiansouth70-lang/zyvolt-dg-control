import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Unified concentric corner radius tokens
class ZynvoRadius {
  static const double card = 16.0;
  static const double control = 12.0;
  static const double nested = 8.0;
  static const double badge = 4.0;
}

/// Strict 8pt spacing grid system
class ZynvoSpace {
  static const double micro = 4.0; // Tight icon-to-label / inner badge only
  static const double x1 = 8.0;
  static const double x2 = 16.0;
  static const double x3 = 24.0;
  static const double x4 = 32.0;
  static const double x5 = 40.0;
  static const double x6 = 48.0;
}

/// Strict 4-size typographic scale across the entire app
class ZynvoType {
  static const double xs = 12.0; // Metadata, captions, nav labels, units, badges
  static const double sm = 14.0; // Body, list items, buttons, form controls
  static const double lg = 20.0; // Screen/dialog titles, section headings, readouts
  static const double hero = 40.0; // Primary live voltage & splash brand mark
}

class ZynvoPalette {
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color glassSurface;
  final Color glassDock;
  final Color glassHighlight;
  final Color chassisTop;
  final Color chassisBottom;
  final Color wellBg;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textSec;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color ok;
  final Color info;
  final Color warning;
  final Color danger;
  final Color ambientTop;
  final Color ambientSide;

  const ZynvoPalette({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.glassSurface,
    required this.glassDock,
    required this.glassHighlight,
    required this.chassisTop,
    required this.chassisBottom,
    required this.wellBg,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textSec,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.ok,
    required this.info,
    required this.warning,
    required this.danger,
    required this.ambientTop,
    required this.ambientSide,
  });

  static const ZynvoPalette dark = ZynvoPalette(
    isDark: true,
    bg: Color(0xFF0E1116),
    surface: Color(0xFF191E24),
    surfaceAlt: Color(0xFF212830),
    glassSurface: Color(0xB81A2028),
    glassDock: Color(0xCC161B22),
    glassHighlight: Color(0x26FFFFFF),
    chassisTop: Color(0xC2212832),
    chassisBottom: Color(0xB0161B22),
    wellBg: Color(0xB312161C),
    border: Color(0x1CFFFFFF),
    borderStrong: Color(0x30FFFFFF),
    text: Color(0xFFF0F3F6),
    textSec: Color(0xFFAEB8C4),
    muted: Color(0xFF7D8794),
    accent: Color(0xFFC87E1E),
    onAccent: Color(0xFF111418),
    ok: Color(0xFF2B8A5C),
    info: Color(0xFF3E82B0),
    warning: Color(0xFFC87E1E),
    danger: Color(0xFFC44540),
    ambientTop: Color(0xFF224258),
    ambientSide: Color(0xFF423018),
  );

  static const ZynvoPalette light = ZynvoPalette(
    isDark: false,
    bg: Color(0xFFF1F2EE),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE7E8E4),
    glassSurface: Color(0xC7FFFFFF),
    glassDock: Color(0xD9FFFFFF),
    glassHighlight: Color(0xE6FFFFFF),
    chassisTop: Color(0xD6FFFFFF),
    chassisBottom: Color(0xB8F7F8F5),
    wellBg: Color(0xB3E4E6E2),
    border: Color(0x1812161A),
    borderStrong: Color(0x2B12161A),
    text: Color(0xFF15191E),
    textSec: Color(0xFF4A535E),
    muted: Color(0xFF6B7480),
    accent: Color(0xFFB86B14),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF1E774B),
    info: Color(0xFF226B9E),
    warning: Color(0xFFB86B14),
    danger: Color(0xFFB83732),
    ambientTop: Color(0xFFBFD7E8),
    ambientSide: Color(0xFFEBD7BF),
  );

  static ZynvoPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  TextStyle displayStyle({
    double size = ZynvoType.lg,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  TextStyle monoStyle({
    double size = ZynvoType.xs,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return GoogleFonts.ibmPlexMono(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      letterSpacing: letterSpacing,
      height: height,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  TextStyle bodyStyle({
    double size = ZynvoType.sm,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      letterSpacing: letterSpacing,
      height: height,
    );
  }
}

class ZynvoTheme {
  static ThemeData build(bool isDark) {
    final p = isDark ? ZynvoPalette.dark : ZynvoPalette.light;
    final base = isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    return base.copyWith(
      brightness: isDark ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme(
        brightness: isDark ? Brightness.dark : Brightness.light,
        primary: p.accent,
        onPrimary: p.onAccent,
        secondary: p.info,
        onSecondary: Colors.white,
        error: p.danger,
        onError: Colors.white,
        surface: p.surface,
        onSurface: p.text,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor: p.text,
        displayColor: p.text,
      ),
      dividerColor: p.border,
      splashColor: p.accent.withAlpha(24),
      highlightColor: Colors.transparent,
    );
  }
}
