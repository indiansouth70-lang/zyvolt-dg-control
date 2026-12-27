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

/// Sculpted Monoblock Titanium (Dark) / Porcelain (Light) Chassis Card
class ObsidianChassisCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const ObsidianChassisCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 24,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.chassisTop, p.chassisBottom],
        ),
        border: Border.all(color: p.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: p.isDark
                ? Colors.black.withAlpha(115)
                : const Color(0xFF0F172A).withAlpha(18),
            blurRadius: p.isDark ? 24 : 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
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

/// Recessed Machined Alloy Multi-Way Gliding Switch (2-Way or 3-Way)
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
    final activeIdx = options.indexWhere((o) => o.value == value).clamp(0, options.length - 1);
    final alignX = options.length <= 1
        ? 0.0
        : -1.0 + (2.0 * activeIdx / (options.length - 1));

    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.wellBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.border, width: 1),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = constraints.maxWidth / options.length;
          return Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 340),
                curve: Curves.easeOutCubic,
                alignment: Alignment(alignX, 0),
                child: Container(
                  width: pillWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: p.isDark
                          ? const [Color(0xFF272B35), Color(0xFF171A21)]
                          : const [Color(0xFFFFFFFF), Color(0xFFF3F2EE)],
                    ),
                    border: Border.all(
                      color: p.isDark
                          ? Colors.white.withAlpha(30)
                          : const Color(0xFF0F172A).withAlpha(20),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.isDark
                            ? Colors.black.withAlpha(140)
                            : const Color(0xFF0F172A).withAlpha(26),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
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
                                  shape: BoxShape.circle,
                                  color: active ? opt.dotColor : p.borderStrong,
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              opt.label,
                              style: p.bodyStyle(
                                size: 12,
                                weight: active ? FontWeight.w600 : FontWeight.w500,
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
                            color: widget.signalColor.withAlpha(55),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(-0.3, -0.35),
                      radius: 0.95,
                      colors: p.isDark
                          ? const [Color(0xFF282D38), Color(0xFF12151C)]
                          : const [Color(0xFFFFFFFF), Color(0xFFE7E5DD)],
                    ),
                    border: Border.all(
                      color: p.isDark
                          ? Colors.white.withAlpha(24)
                          : const Color(0xFF0F172A).withAlpha(18),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        widget.icon,
                        size: 21,
                        color: widget.enabled ? widget.signalColor : p.muted,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.label,
                        style: p.monoStyle(
                          size: 9.5,
                          weight: FontWeight.w700,
                          color: p.text,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.enabled
              ? (_pressing ? 'Keep holding...' : 'Hold 1.2s')
              : 'Locked',
          style: p.monoStyle(
            size: 9.2,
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
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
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
