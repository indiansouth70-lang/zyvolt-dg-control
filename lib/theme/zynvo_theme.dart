import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ZynvoRadius {
  static const double card = 16.0;
  static const double control = 12.0;
  static const double nested = 8.0;
  static const double badge = 4.0;
}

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
    bg: Color(0xFF111418),
    surface: Color(0xFF191E24),
    surfaceAlt: Color(0xFF212830),
    chassisTop: Color(0xFF191E24),
    chassisBottom: Color(0xFF191E24),
    wellBg: Color(0xFF13171C),
    border: Color(0x16FFFFFF),
    borderStrong: Color(0x29FFFFFF),
    text: Color(0xFFECEFF3),
    textSec: Color(0xFFA4AEB9),
    muted: Color(0xFF727C88),
    accent: Color(0xFFC87E1E),
    onAccent: Color(0xFF111418),
    ok: Color(0xFF2B8A5C),
    info: Color(0xFF3E82B0),
    warning: Color(0xFFC87E1E),
    danger: Color(0xFFC44540),
  );

  static const ZynvoPalette light = ZynvoPalette(
    isDark: false,
    bg: Color(0xFFF3F3F0),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE8E9E6),
    chassisTop: Color(0xFFFFFFFF),
    chassisBottom: Color(0xFFFFFFFF),
    wellBg: Color(0xFFE8E9E6),
    border: Color(0x1712161A),
    borderStrong: Color(0x2912161A),
    text: Color(0xFF171B20),
    textSec: Color(0xFF4E5661),
    muted: Color(0xFF737B86),
    accent: Color(0xFFB86B14),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF1E774B),
    info: Color(0xFF226B9E),
    warning: Color(0xFFB86B14),
    danger: Color(0xFFB83732),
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
    return GoogleFonts.inter(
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
    return GoogleFonts.inter(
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
