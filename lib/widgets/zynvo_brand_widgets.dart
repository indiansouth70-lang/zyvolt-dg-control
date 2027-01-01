import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';

/// Bespoke ZYNVO Architectural Monogram — Dual Power Bus Bars + Stepped Sync Bridge
class ZynvoLogoMark extends StatelessWidget {
  final double size;
  final Color primary;
  final Color accent;

  const ZynvoLogoMark({
    super.key,
    this.size = 24,
    required this.primary,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _ZynvoLogoPainter(primary: primary, accent: accent),
    );
  }
}

class _ZynvoLogoPainter extends CustomPainter {
  final Color primary;
  final Color accent;

  const _ZynvoLogoPainter({required this.primary, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 40.0;
    final sy = size.height / 40.0;

    final primaryPaint = Paint()
      ..color = primary
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final accentPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Top Machined Mains Bus Rail
    final topBar = Path()
      ..moveTo(6.5 * sx, 8.5 * sy)
      ..lineTo(33.0 * sx, 8.5 * sy)
      ..lineTo(28.2 * sx, 14.0 * sy)
      ..lineTo(6.5 * sx, 14.0 * sy)
      ..close();
    canvas.drawPath(topBar, primaryPaint);

    // Upper High-Voltage AMF Sync Bridge
    final upperBolt = Path()
      ..moveTo(25.4 * sx, 14.0 * sy)
      ..lineTo(32.2 * sx, 14.0 * sy)
      ..lineTo(21.8 * sx, 21.1 * sy)
      ..lineTo(16.2 * sx, 21.1 * sy)
      ..close();
    canvas.drawPath(upperBolt, accentPaint);

    // Lower High-Voltage AMF Sync Bridge
    final lowerBolt = Path()
      ..moveTo(23.8 * sx, 18.9 * sy)
      ..lineTo(18.2 * sx, 18.9 * sy)
      ..lineTo(7.8 * sx, 26.0 * sy)
      ..lineTo(14.6 * sx, 26.0 * sy)
      ..close();
    canvas.drawPath(lowerBolt, accentPaint);

    // Bottom Machined DG Bus Rail
    final bottomBar = Path()
      ..moveTo(11.8 * sx, 26.0 * sy)
      ..lineTo(33.5 * sx, 26.0 * sy)
      ..lineTo(33.5 * sx, 31.5 * sy)
      ..lineTo(7.0 * sx, 31.5 * sy)
      ..close();
    canvas.drawPath(bottomBar, primaryPaint);
  }

  @override
  bool shouldRepaint(covariant _ZynvoLogoPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.accent != accent;
}

/// Soft Atmospheric Ambient Light Backdrop (GPU-cached via RepaintBoundary)
class ZynvoAmbientBackground extends StatelessWidget {
  final Widget child;
  final Color? tintColor;

  const ZynvoAmbientBackground({
    super.key,
    required this.child,
    this.tintColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final topColor = tintColor ?? p.ambientTop;
    final topAlpha = p.isDark ? 92 : 95;
    final sideAlpha = p.isDark ? 72 : 85;
    final lowAlpha = p.isDark ? 44 : 52;

    return ColoredBox(
      color: p.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.82),
                    radius: 1.05,
                    colors: [
                      topColor.withAlpha(topAlpha),
                      topColor.withAlpha(0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          RepaintBoundary(
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(1.05, -0.05),
                        radius: 0.92,
                        colors: [
                          p.ambientSide.withAlpha(sideAlpha),
                          p.ambientSide.withAlpha(0),
                        ],
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.95, 0.78),
                        radius: 0.98,
                        colors: [
                          p.ambientTop.withAlpha(lowAlpha),
                          p.ambientTop.withAlpha(0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Zero-Jank Layered Glass Surface (no offscreen BackdropFilter blur pass)
class ZynvoGlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final double blurSigma;
  final Color? tintColor;
  final Color? borderColor;
  final double borderWidth;

  const ZynvoGlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(ZynvoSpace.x2),
    this.borderRadius = ZynvoRadius.card,
    this.blurSigma = 0,
    this.tintColor,
    this.borderColor,
    this.borderWidth = 1,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final radius = BorderRadius.circular(borderRadius);
    final baseTop = tintColor ?? (p.isDark ? const Color(0xE0212832) : const Color(0xEBFFFFFF));
    final baseBottom = tintColor ?? (p.isDark ? const Color(0xD6161B22) : const Color(0xDCF6F7F4));

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [baseTop, baseBottom],
        ),
        border: Border.all(
          color: borderColor ?? p.borderStrong,
          width: borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: p.isDark
                ? Colors.black.withAlpha(76)
                : const Color(0xFF0F172A).withAlpha(16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Layered Glass Card (aligned to ZynvoRadius.card & 8pt grid)
class ObsidianChassisCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const ObsidianChassisCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(ZynvoSpace.x2),
    this.borderRadius = ZynvoRadius.card,
  });

  @override
  Widget build(BuildContext context) {
    return ZynvoGlassSurface(
      padding: padding,
      borderRadius: borderRadius,
      child: child,
    );
  }
}

class SegmentOption<T> {
  final T value;
  final String label;
  final Color? dotColor;

  const SegmentOption({
    required this.value,
    required this.label,
    this.dotColor,
  });
}

/// Recessed Multi-Way Gliding Switch (zero-jank, 8pt height, concentric 12/8px corners)
class ObsidianSlidingSegment<T> extends StatelessWidget {
  final T value;
  final List<SegmentOption<T>> options;
  final ValueChanged<T> onChanged;

  const ObsidianSlidingSegment({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final activeIdx =
        options.indexWhere((o) => o.value == value).clamp(0, options.length - 1);
    final alignX = options.length <= 1
        ? 0.0
        : -1.0 + (2.0 * activeIdx / (options.length - 1));

    return Container(
      height: ZynvoSpace.x6,
      padding: const EdgeInsets.all(ZynvoSpace.micro),
      decoration: BoxDecoration(
        color: p.isDark ? const Color(0xD912161C) : const Color(0xCCE4E6E2),
        borderRadius: BorderRadius.circular(ZynvoRadius.control),
        border: Border.all(color: p.borderStrong, width: 1),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = constraints.maxWidth / options.length;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment(alignX, 0),
                child: Container(
                  width: pillWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: p.isDark
                          ? const [Color(0xFF2B3440), Color(0xFF1F262F)]
                          : const [Color(0xFFFFFFFF), Color(0xFFF3F4F1)],
                    ),
                    borderRadius: BorderRadius.circular(ZynvoRadius.nested),
                    border: Border.all(
                      color: p.isDark
                          ? Colors.white.withAlpha(36)
                          : const Color(0xFF0F172A).withAlpha(24),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.isDark
                            ? Colors.black.withAlpha(72)
                            : const Color(0xFF0F172A).withAlpha(18),
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
                  Row(
                    children: options.map((opt) {
                      final active = opt.value == value;
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            ZynvoHaptics.select();
                            onChanged(opt.value);
                          },
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (opt.dotColor != null) ...[
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(2),
                                      color:
                                          active ? opt.dotColor : p.borderStrong,
                                    ),
                                  ),
                                  const SizedBox(width: ZynvoSpace.micro),
                                ],
                                Text(
                                  opt.label,
                                  style: p.bodyStyle(
                                    size: ZynvoType.xs,
                                    weight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: active ? p.text : p.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              );
            },
          ),
      );
  }
}

/// Tactile Circular Press-and-Hold (1.2s) Machined Ignition Dial with Progress Ring
class ObsidianIgnitionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color signalColor;
  final bool enabled;
  final VoidCallback onPressed;
  final Duration holdDuration;

  const ObsidianIgnitionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.signalColor,
    required this.enabled,
    required this.onPressed,
    this.holdDuration = const Duration(milliseconds: 1200),
  });

  @override
  State<ObsidianIgnitionButton> createState() => _ObsidianIgnitionButtonState();
}

class _ObsidianIgnitionButtonState extends State<ObsidianIgnitionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _holdCtrl;
  bool _pressing = false;
  int _lastPulseStep = 0;

  @override
  void initState() {
    super.initState();
    _holdCtrl = AnimationController(
      vsync: this,
      duration: widget.holdDuration,
    )
      ..addListener(_onHoldTick)
      ..addStatusListener(_onHoldStatus);
  }

  @override
  void didUpdateWidget(covariant ObsidianIgnitionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && (_pressing || _holdCtrl.value > 0)) {
      _cancelHold();
    }
  }

  @override
  void dispose() {
    _holdCtrl.dispose();
    super.dispose();
  }

  void _onHoldTick() {
    if (!_pressing) return;
    final step = (_holdCtrl.value * 4).floor();
    if (step > _lastPulseStep && step < 4) {
      _lastPulseStep = step;
      ZynvoHaptics.tap();
    }
  }

  void _onHoldStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _pressing) {
      _pressing = false;
      _lastPulseStep = 0;
      ZynvoHaptics.heavy();
      widget.onPressed();
      _holdCtrl.reverse();
    }
  }

  void _startHold() {
    if (!widget.enabled) return;
    ZynvoHaptics.tap();
    _lastPulseStep = 0;
    setState(() => _pressing = true);
    _holdCtrl.forward(from: 0);
  }

  void _cancelHold() {
    if (!_pressing && _holdCtrl.value == 0) return;
    setState(() => _pressing = false);
    _lastPulseStep = 0;
    _holdCtrl.animateBack(
      0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final ringColor = widget.enabled ? widget.signalColor : p.borderStrong;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTapDown: widget.enabled ? (_) => _startHold() : null,
          onTapUp: widget.enabled ? (_) => _cancelHold() : null,
          onTapCancel: _cancelHold,
          child: AnimatedBuilder(
            animation: _holdCtrl,
            builder: (context, child) {
              return Transform.scale(
                scale: _pressing ? 0.94 : 1.0,
                child: SizedBox(
                  width: 90,
                  height: 90,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _HoldProgressRingPainter(
                            progress: _holdCtrl.value,
                            color: widget.signalColor,
                            trackColor: p.borderStrong.withAlpha(65),
                          ),
                        ),
                      ),
                      child!,
                    ],
                  ),
                ),
              );
            },
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: widget.enabled ? 1.0 : 0.48,
              child: Container(
                width: 80,
                height: 80,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.wellBg,
                  border: Border.all(
                    color: ringColor.withAlpha(widget.enabled ? 185 : 90),
                    width: 1.6,
                  ),
                  boxShadow: widget.enabled
                      ? [
                          BoxShadow(
                            color: p.isDark
                                ? Colors.black.withAlpha(72)
                                : const Color(0xFF0F172A).withAlpha(20),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.isDark
                        ? const Color(0xCC1F262E)
                        : const Color(0xEBFFFFFF),
                    border: Border.all(
                      color: p.isDark
                          ? Colors.white.withAlpha(28)
                          : const Color(0xFF0F172A).withAlpha(22),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        widget.icon,
                        size: 20,
                        color: widget.enabled ? widget.signalColor : p.muted,
                      ),
                      const SizedBox(height: ZynvoSpace.micro),
                      Text(
                        widget.label,
                        style: p.monoStyle(
                          size: ZynvoType.xs,
                          weight: FontWeight.w700,
                          color: p.text,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: ZynvoSpace.x1),
        Text(
          widget.enabled
              ? (_pressing ? 'Holding...' : 'Hold 1.2s')
              : 'Locked',
          style: p.monoStyle(
            size: ZynvoType.xs,
            weight: FontWeight.w600,
            color: _pressing ? widget.signalColor : p.muted,
          ),
        ),
      ],
    );
  }
}

class _HoldProgressRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  const _HoldProgressRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide / 2) - 2.0;

    if (progress <= 0.001) return;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _HoldProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Live 50Hz AC Oscilloscope Sine Wave Widget
class LiveAcWaveWidget extends StatefulWidget {
  final bool active;
  final Color color;
  final double width;
  final double height;

  const LiveAcWaveWidget({
    super.key,
    required this.active,
    required this.color,
    this.width = 46,
    this.height = 16,
  });

  @override
  State<LiveAcWaveWidget> createState() => _LiveAcWaveWidgetState();
}

class _LiveAcWaveWidgetState extends State<LiveAcWaveWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (widget.active) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant LiveAcWaveWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) {
          return CustomPaint(
            size: Size(widget.width, widget.height),
            painter: _SineWavePainter(
              phase: _ctrl.value * 2 * math.pi,
              active: widget.active,
              color: widget.color,
            ),
          );
        },
      ),
    );
  }
}

class _SineWavePainter extends CustomPainter {
  final double phase;
  final bool active;
  final Color color;

  const _SineWavePainter({
    required this.phase,
    required this.active,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final paint = Paint()
      ..color = active ? color : color.withAlpha(75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final path = Path();
    if (!active) {
      path.moveTo(0, midY);
      path.lineTo(size.width, midY);
    } else {
      final amp = (size.height / 2) - 2.2;
      const cycles = 2.0;
      for (double x = 0; x <= size.width; x += 1.5) {
        final t = (x / size.width) * cycles * 2 * math.pi;
        final y = midY + math.sin(t - phase) * amp;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SineWavePainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.active != active ||
      oldDelegate.color != color;
}

/// Custom Crisp Industrial Icons (Mains Utility Tower, DG Canopy Set, Facility Load)
class MainsTowerIcon extends StatelessWidget {
  final double size;
  final Color color;

  const MainsTowerIcon({super.key, this.size = 20, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _MainsTowerPainter(color),
    );
  }
}

class _MainsTowerPainter extends CustomPainter {
  final Color color;
  const _MainsTowerPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 28.0;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawLine(Offset(14 * s, 3 * s), Offset(8.5 * s, 25 * s), p);
    canvas.drawLine(Offset(14 * s, 3 * s), Offset(19.5 * s, 25 * s), p);
    canvas.drawLine(Offset(6 * s, 9 * s), Offset(22 * s, 9 * s), p);
    canvas.drawLine(Offset(4.5 * s, 15 * s), Offset(23.5 * s, 15 * s), p);
    canvas.drawLine(Offset(9.8 * s, 20.5 * s), Offset(18.2 * s, 20.5 * s), p);
    canvas.drawLine(Offset(6.5 * s, 25 * s), Offset(21.5 * s, 25 * s), p);
  }

  @override
  bool shouldRepaint(covariant _MainsTowerPainter oldDelegate) =>
      oldDelegate.color != color;
}

class DgCanopyIcon extends StatelessWidget {
  final double size;
  final Color color;

  const DgCanopyIcon({super.key, this.size = 20, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _DgCanopyPainter(color),
    );
  }
}

class _DgCanopyPainter extends CustomPainter {
  final Color color;
  const _DgCanopyPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 28.0;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Exhaust chimney
    canvas.drawLine(Offset(8.5 * s, 9 * s), Offset(8.5 * s, 4.5 * s), p);
    canvas.drawLine(Offset(8.5 * s, 4.5 * s), Offset(10.8 * s, 4.5 * s), p);
    // Acoustic canopy housing
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4 * s, 9 * s, 20 * s, 13 * s),
        Radius.circular(2.5 * s),
      ),
      p,
    );
    // Radiator louvers
    canvas.drawLine(Offset(8 * s, 13 * s), Offset(8 * s, 18 * s), p);
    canvas.drawLine(Offset(11.5 * s, 13 * s), Offset(11.5 * s, 18 * s), p);
    // Control window
    canvas.drawRect(Rect.fromLTWH(16 * s, 12.5 * s, 4.5 * s, 3.8 * s), p);
    // Base skid
    canvas.drawLine(Offset(3 * s, 24 * s), Offset(25 * s, 24 * s), p);
  }

  @override
  bool shouldRepaint(covariant _DgCanopyPainter oldDelegate) =>
      oldDelegate.color != color;
}

class LoadFacilityIcon extends StatelessWidget {
  final double size;
  final Color color;

  const LoadFacilityIcon({super.key, this.size = 22, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LoadFacilityPainter(color),
    );
  }
}

class _LoadFacilityPainter extends CustomPainter {
  final Color color;
  const _LoadFacilityPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 28.0;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Roof + building frame
    final roof = Path()
      ..moveTo(4 * s, 12.5 * s)
      ..lineTo(14 * s, 4.5 * s)
      ..lineTo(24 * s, 12.5 * s);
    canvas.drawPath(roof, p);

    canvas.drawLine(Offset(6.5 * s, 11 * s), Offset(6.5 * s, 24 * s), p);
    canvas.drawLine(Offset(21.5 * s, 11 * s), Offset(21.5 * s, 24 * s), p);
    canvas.drawLine(Offset(4.5 * s, 24 * s), Offset(23.5 * s, 24 * s), p);

    // Center energy bolt
    final bolt = Path()
      ..moveTo(15.2 * s, 11.5 * s)
      ..lineTo(11.4 * s, 16.5 * s)
      ..lineTo(14.5 * s, 16.5 * s)
      ..lineTo(12.8 * s, 21.2 * s)
      ..lineTo(16.8 * s, 15.8 * s)
      ..lineTo(13.8 * s, 15.8 * s)
      ..close();
    canvas.drawPath(bolt, p);
  }

  @override
  bool shouldRepaint(covariant _LoadFacilityPainter oldDelegate) =>
      oldDelegate.color != color;
}
