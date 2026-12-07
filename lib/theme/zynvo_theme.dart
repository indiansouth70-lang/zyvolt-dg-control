import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ZynvoPalette {
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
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

  const ZynvoPalette({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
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
  });

  static const ZynvoPalette dark = ZynvoPalette(
    isDark: true,
    bg: Color(0xFF07090D),
    surface: Color(0xFF12151C),
    surfaceAlt: Color(0xFF181C24),
    chassisTop: Color(0xFF171A22),
    chassisBottom: Color(0xFF0E1117),
    wellBg: Color(0xFF0B0D12),
    border: Color(0x18FFFFFF),
    borderStrong: Color(0x2EFFFFFF),
    text: Color(0xFFF5F7FA),
    textSec: Color(0xFFA5AEBC),
    muted: Color(0xFF6E7787),
    accent: Color(0xFFF59E0B),
    onAccent: Color(0xFF090B10),
    ok: Color(0xFF22C55E),
    info: Color(0xFF38BDF8),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
  );

  static const ZynvoPalette light = ZynvoPalette(
    isDark: false,
    bg: Color(0xFFF4F3EF),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFEBEBE6),
    chassisTop: Color(0xFFFFFFFF),
    chassisBottom: Color(0xFFF7F6F2),
    wellBg: Color(0xFFE9E9E4),
    border: Color(0x1A121316),
    borderStrong: Color(0x2E121316),
    text: Color(0xFF121316),
    textSec: Color(0xFF4B5260),
    muted: Color(0xFF7B8393),
    accent: Color(0xFFD97706),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF16A34A),
    info: Color(0xFF0284C7),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  );

  static ZynvoPalette of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  TextStyle displayStyle({
    double size = 18,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return GoogleFonts.sora(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  TextStyle monoStyle({
    double size = 12,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
  }) {
    return GoogleFonts.ibmPlexMono(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      letterSpacing: letterSpacing,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  TextStyle bodyStyle({
    double size = 13,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? letterSpacing,
  }) {
    return GoogleFonts.sora(
      fontSize: size,
      fontWeight: weight,
      color: color ?? text,
      letterSpacing: letterSpacing,
    );
  }
}

class ZynvoTheme {
  static ThemeData build(bool isDark) {
    final p = isDark ? ZynvoPalette.dark : ZynvoPalette.light;
    final base = isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);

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
      textTheme: GoogleFonts.soraTextTheme(base.textTheme).apply(
        bodyColor: p.text,
        displayColor: p.text,
      ),
      dividerColor: p.border,
      splashColor: p.accent.withAlpha(24),
      highlightColor: Colors.transparent,
    );
  }
}
