import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppAssets {
  static const String logo = 'file_000000003ec48208af56d581a069948c.png';
}

const TextStyle kTabularStyle = TextStyle(
  fontFeatures: [FontFeature.tabularFigures()],
);

class AppThemeController extends ChangeNotifier {
  AppThemeController._();
  static final AppThemeController instance = AppThemeController._();

  static const String _prefKey = 'zyvolt_theme_mode_v1';
  ThemeMode _mode = ThemeMode.dark;

  ThemeMode get mode => _mode;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'light') {
        _mode = ThemeMode.light;
      } else if (saved == 'system') {
        _mode = ThemeMode.system;
      } else {
        _mode = ThemeMode.dark;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setMode(ThemeMode next) async {
    if (_mode == next) return;
    _mode = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = switch (next) {
        ThemeMode.light => 'light',
        ThemeMode.system => 'system',
        ThemeMode.dark => 'dark',
      };
      await prefs.setString(_prefKey, raw);
    } catch (_) {}
  }

  Future<void> toggleBrightness(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await setMode(isDark ? ThemeMode.light : ThemeMode.dark);
  }
}

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color onAccent;
  final Color ok;
  final Color danger;
  final Color warning;
  final Color info;
  final Color whatsapp;

  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.ok,
    required this.danger,
    required this.warning,
    required this.info,
    required this.whatsapp,
  });

  static const dark = AppPalette(
    bg: Color(0xFF0C1015),
    surface: Color(0xFF141A22),
    surfaceAlt: Color(0xFF1B232E),
    border: Color(0xFF25303F),
    borderStrong: Color(0xFF354458),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFFCBD5E1),
    textMuted: Color(0xFF8494A7),
    accent: Color(0xFFF59E0B),
    onAccent: Color(0xFF0C1015),
    ok: Color(0xFF10B981),
    danger: Color(0xFFEF4444),
    warning: Color(0xFFF59E0B),
    info: Color(0xFF38BDF8),
    whatsapp: Color(0xFF22C55E),
  );

  static const light = AppPalette(
    bg: Color(0xFFF2F4F7),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFE9EEF5),
    border: Color(0xFFD5DDE7),
    borderStrong: Color(0xFFB4C0CF),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFFD97706),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF059669),
    danger: Color(0xFFDC2626),
    warning: Color(0xFFD97706),
    info: Color(0xFF0284C7),
    whatsapp: Color(0xFF16A34A),
  );

  @override
  AppPalette copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? onAccent,
    Color? ok,
    Color? danger,
    Color? warning,
    Color? info,
    Color? whatsapp,
  }) {
    return AppPalette(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      ok: ok ?? this.ok,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      whatsapp: whatsapp ?? this.whatsapp,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      ok: Color.lerp(ok, other.ok, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      info: Color.lerp(info, other.info, t)!,
      whatsapp: Color.lerp(whatsapp, other.whatsapp, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get pal =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}

class AppThemes {
  static ThemeData dark() => _build(Brightness.dark, AppPalette.dark);
  static ThemeData light() => _build(Brightness.light, AppPalette.light);

  static ThemeData _build(Brightness brightness, AppPalette p) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: brightness,
    ).copyWith(
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.info,
      error: p.danger,
      surface: p.surface,
      onSurface: p.textPrimary,
      outline: p.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: p.bg,
      extensions: [p],
      appBarTheme: AppBarTheme(
        backgroundColor: p.surface,
        foregroundColor: p.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        shape: Border(bottom: BorderSide(color: p.border, width: 1)),
        titleTextStyle: TextStyle(
          color: p.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surfaceAlt,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: p.danger),
        ),
        labelStyle: TextStyle(color: p.textMuted, fontSize: 13),
        hintStyle: TextStyle(color: p.textMuted, fontSize: 13.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          side: BorderSide(color: p.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.accent.withAlpha(36),
        elevation: 0,
        height: 66,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? p.accent : p.textMuted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: active ? p.accent : p.textMuted,
          );
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          side: WidgetStateProperty.all(BorderSide(color: p.borderStrong)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return p.accent;
            }
            return p.surfaceAlt;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return p.onAccent;
            }
            return p.textSecondary;
          }),
          textStyle: WidgetStateProperty.all(
            const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ),
    );
  }
}

void showAppSnack(
  BuildContext context,
  String message, {
  bool isError = false,
  int seconds = 2,
}) {
  final p = context.pal;
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: isError ? p.danger : p.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      backgroundColor: p.surfaceAlt,
      elevation: 4,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: isError ? p.danger : p.borderStrong),
      ),
      duration: Duration(seconds: seconds),
    ),
  );
}

class ZyvoltLogoMark extends StatelessWidget {
  final double size;
  final double radius;

  const ZyvoltLogoMark({super.key, this.size = 36, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        color: p.surfaceAlt,
        child: Image.asset(
          AppAssets.logo,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * 3).round(),
          errorBuilder: (_, __, ___) => Icon(
            Icons.bolt_rounded,
            color: p.accent,
            size: size * 0.6,
          ),
        ),
      ),
    );
  }
}

class SignalBars extends StatelessWidget {
  final int bars; // 0..4
  final Color activeColor;
  final Color inactiveColor;

  const SignalBars({
    super.key,
    required this.bars,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  Widget build(BuildContext context) {
    const heights = [5.0, 8.0, 11.0, 14.0];
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (int i = 0; i < 4; i++)
          Container(
            width: 3,
            height: heights[i],
            margin: EdgeInsets.only(left: i == 0 ? 0 : 2),
            decoration: BoxDecoration(
              color: i < bars ? activeColor : inactiveColor,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
      ],
    );
  }
}

/// Scroll-safe press-and-hold confirmation button.
/// Tolerates small finger movement (up to 18px) without falsely cancelling inside ListView.
class HoldConfirmButton extends StatefulWidget {
  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool enabled;
  final Duration holdDuration;
  final VoidCallback onConfirmed;
  final VoidCallback? onShortPress;
  final VoidCallback? onDisabledTap;

  const HoldConfirmButton({
    super.key,
    required this.label,
    this.subtitle = 'Hold 1 sec',
    required this.icon,
    required this.color,
    required this.enabled,
    this.holdDuration = const Duration(milliseconds: 950),
    required this.onConfirmed,
    this.onShortPress,
    this.onDisabledTap,
  });

  @override
  State<HoldConfirmButton> createState() => _HoldConfirmButtonState();
}

class _HoldConfirmButtonState extends State<HoldConfirmButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Offset? _downPos;
  bool _pressing = false;
  bool _completed = false;
  bool _abortedByDrag = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _completed = true;
          _pressing = false;
          HapticFeedback.heavyImpact();
          if (mounted) setState(() {});
          widget.onConfirmed();
          _controller.reset();
        }
      });
  }

  @override
  void didUpdateWidget(covariant HoldConfirmButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _pressing) {
      _cancelHold(resetDrag: true);
    }
  }

  void _onPointerDown(PointerDownEvent e) {
    if (!widget.enabled) {
      widget.onDisabledTap?.call();
      return;
    }
    _downPos = e.position;
    _completed = false;
    _abortedByDrag = false;
    setState(() => _pressing = true);
    HapticFeedback.selectionClick();
    _controller.forward(from: 0);
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!_pressing || _downPos == null) return;
    if ((e.position - _downPos!).distance > 18.0) {
      _abortedByDrag = true;
      _cancelHold(resetDrag: false);
    }
  }

  void _onPointerUp(PointerUpEvent e) {
    if (!widget.enabled) return;
    final wasPressing = _pressing;
    final wasCompleted = _completed;
    final wasDragged = _abortedByDrag;
    _cancelHold(resetDrag: true);
    if (wasPressing && !wasCompleted && !wasDragged) {
      widget.onShortPress?.call();
    }
  }

  void _cancelHold({required bool resetDrag}) {
    _downPos = null;
    if (resetDrag) _abortedByDrag = false;
    if (_pressing && mounted) {
      setState(() => _pressing = false);
    } else {
      _pressing = false;
    }
    if (!_completed && _controller.value > 0) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = widget.enabled ? widget.color : p.textMuted;

    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: (_) => _cancelHold(resetDrag: true),
      child: AnimatedOpacity(
        opacity: widget.enabled ? 1.0 : 0.48,
        duration: const Duration(milliseconds: 160),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: widget.enabled ? c.withAlpha(24) : p.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.enabled
                  ? (_pressing ? c : c.withAlpha(140))
                  : p.border,
              width: _pressing ? 1.6 : 1.1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (_, __) {
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: _controller.value,
                          heightFactor: 1,
                          child: ColoredBox(color: c.withAlpha(72)),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 12,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(widget.icon, color: c, size: 19),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: widget.enabled ? c : p.textMuted,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (widget.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          widget.subtitle,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
