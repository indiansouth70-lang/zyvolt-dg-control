import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../models/controller_models.dart';
import '../theme/zynvo_theme.dart';
import '../utils/haptics.dart';
import 'zynvo_brand_widgets.dart';

/// 3D Hardware Stage with Pixel-Aligned Live Electrical & Mechanical Animations
class HardwareStudioStage extends StatefulWidget {
  final ControllerTelemetry telemetry;
  final LoadSource activeSource;

  const HardwareStudioStage({
    super.key,
    required this.telemetry,
    required this.activeSource,
  });

  @override
  State<HardwareStudioStage> createState() => _HardwareStudioStageState();
}

class _HardwareStudioStageState extends State<HardwareStudioStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final t = widget.telemetry;
    final showDg = widget.activeSource == LoadSource.dg;

    final dgRunning = t.connected &&
        (t.engineState == EngineState.running ||
            t.engineState == EngineState.cooldown ||
            t.loadSource == LoadSource.dg);
    final dgCranking = t.connected && t.engineState == EngineState.cranking;
    final dgOnLoad = t.connected && t.loadSource == LoadSource.dg;
    final mainsLive = t.connected && (t.mainsPresent || t.mainsVoltage > 160);
    final mainsOnLoad = t.connected && t.loadSource == LoadSource.mains;

    final stageFeedsLoad =
        t.connected && t.loadSource == widget.activeSource && t.loadSource != LoadSource.none;
    final feederColor = showDg ? p.ok : p.info;

    return SizedBox(
      height: 196,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final v = _ctrl.value;

          // Subtle diesel engine rumble or cranking shake on DG image only
          double dx = 0;
          double dy = 0;
          if (showDg && dgCranking) {
            dx = math.sin(v * 2 * math.pi * 14) * 2.1;
            dy = math.cos(v * 2 * math.pi * 11) * 1.4;
          } else if (showDg && dgRunning) {
            dx = math.sin(v * 2 * math.pi * 18) * 0.75;
            dy = math.cos(v * 2 * math.pi * 15) * 0.55;
          }

          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // Expanding studio floor power ripple when active hardware feeds load
              if ((showDg && dgOnLoad) || (!showDg && mainsOnLoad))
                Positioned(
                  bottom: 18,
                  child: CustomPaint(
                    size: const Size(240, 44),
                    painter: _FloorRipplePainter(
                      progress: v,
                      color: feederColor,
                    ),
                  ),
                ),

              // Ground contact shadow
              Positioned(
                bottom: 22,
                child: Container(
                  width: 210,
                  height: 22,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: p.isDark
                            ? Colors.black.withAlpha(190)
                            : const Color(0xFF0F172A).withAlpha(42),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),

              // 3D Hardware Render + Pixel-Locked Overlay
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 360),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: Transform.translate(
                  key: ValueKey(showDg ? 'dg_3d' : 'mains_3d'),
                  offset: Offset(dx, dy),
                  child: SizedBox(
                    width: 268,
                    height: 168,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: Image.asset(
                            showDg
                                ? 'assets/images/zyvolt_dg_3d.png'
                                : 'assets/images/zyvolt_mains_3d.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        if (showDg && (dgRunning || dgCranking))
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _DgLiveOverlayPainter(
                                progress: v,
                                cranking: dgCranking,
                                onLoad: dgOnLoad,
                                okColor: p.ok,
                                warnColor: p.warning,
                              ),
                            ),
                          ),
                        if (!showDg && mainsLive)
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _MainsLiveOverlayPainter(
                                progress: v,
                                onLoad: mainsOnLoad,
                                cyanColor: p.info,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              // Drop feeder cable into Load Bus ONLY when displayed machine is feeding load
              if (stageFeedsLoad)
                Positioned(
                  bottom: 0,
                  child: CustomPaint(
                    size: const Size(24, 24),
                    painter: _FeederDropPainter(
                      progress: v,
                      color: feederColor,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FloorRipplePainter extends CustomPainter {
  final double progress;
  final Color color;

  const _FloorRipplePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (int i = 0; i < 2; i++) {
      final t = (progress + i * 0.5) % 1.0;
      final rx = 58 + t * 56;
      final ry = 10 + t * 11;
      final alpha = ((1.0 - t) * 110).round().clamp(0, 255);
      final paint = Paint()
        ..color = color.withAlpha(alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawOval(
        Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FloorRipplePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

class _DgLiveOverlayPainter extends CustomPainter {
  final double progress;
  final bool cranking;
  final bool onLoad;
  final Color okColor;
  final Color warnColor;

  const _DgLiveOverlayPainter({
    required this.progress,
    required this.cranking,
    required this.onLoad,
    required this.okColor,
    required this.warnColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final ledColor = cranking ? warnColor : okColor;

    // 1. Rising exhaust vapor puffs aligned to chimney stack (x=0.315)
    for (int i = 0; i < 3; i++) {
      final t = (progress * 1.4 + i / 3.0) % 1.0;
      final x = w * 0.315 + math.sin(t * math.pi * 2) * 5.0;
      final y = h * 0.06 - t * 28.0;
      final r = 4.5 + t * 9.5;
      final alpha = ((1.0 - t) * (cranking ? 95 : 68)).round().clamp(0, 255);
      final puffPaint = Paint()
        ..color = (cranking ? warnColor : Colors.white).withAlpha(alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawCircle(Offset(x, y), r, puffPaint);
    }

    // 2. Front-right canopy LED bar glow
    final pulse = 0.65 + 0.35 * math.sin(progress * 2 * math.pi * (cranking ? 4 : 2));
    final ledGlow = Paint()
      ..color = ledColor.withAlpha((pulse * 195).round())
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final ledCore = Paint()
      ..color = Colors.white.withAlpha((pulse * 220).round())
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final p1 = Offset(w * 0.705, h * 0.223);
    final p2 = Offset(w * 0.962, h * 0.254);
    canvas.drawLine(p1, p2, ledGlow);
    canvas.drawLine(p1, p2, ledCore);

    // 3. Built-in HMI control screen backlight glow
    final hmiPaint = Paint()
      ..color = ledColor.withAlpha((pulse * 105).round())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.775, h * 0.30, w * 0.075, h * 0.085),
        const Radius.circular(3),
      ),
      hmiPaint,
    );

    // 4. Radiator louver cooling airflow streaks (running / on-load)
    if (!cranking) {
      for (int i = 0; i < 4; i++) {
        final t = (progress * 1.8 + i * 0.25) % 1.0;
        final xStart = w * (0.37 + t * 0.08);
        final yPos = h * (0.44 + i * 0.055);
        final alpha = (math.sin(t * math.pi) * (onLoad ? 135 : 85)).round().clamp(0, 255);
        final airPaint = Paint()
          ..color = okColor.withAlpha(alpha)
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(xStart, yPos),
          Offset(xStart + 11, yPos),
          airPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DgLiveOverlayPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.cranking != cranking ||
      oldDelegate.onLoad != onLoad;
}

class _MainsLiveOverlayPainter extends CustomPainter {
  final double progress;
  final bool onLoad;
  final Color cyanColor;

  const _MainsLiveOverlayPainter({
    required this.progress,
    required this.onLoad,
    required this.cyanColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Live cyan current pulses traveling down the 3 overhead jumper wires to ceramic bushings
    final wires = [
      (Offset(w * 0.44, h * 0.25), Offset(w * 0.705, h * 0.49)),
      (Offset(w * 0.48, h * 0.27), Offset(w * 0.770, h * 0.49)),
      (Offset(w * 0.52, h * 0.29), Offset(w * 0.830, h * 0.49)),
    ];

    for (int i = 0; i < wires.length; i++) {
      final (start, end) = wires[i];
      final t = (progress * (onLoad ? 2.0 : 1.1) + i * 0.31) % 1.0;
      final ctrlPt = Offset(
        (start.dx + end.dx) * 0.5 + 8,
        (start.dy + end.dy) * 0.5 + 14,
      );
      final pos = _quadBezier(start, ctrlPt, end, t);

      final glow = Paint()
        ..color = cyanColor.withAlpha(onLoad ? 200 : 120)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      final core = Paint()..color = Colors.white.withAlpha(onLoad ? 235 : 165);

      canvas.drawCircle(pos, onLoad ? 3.6 : 2.6, glow);
      canvas.drawCircle(pos, onLoad ? 1.6 : 1.1, core);
    }

    // 2. Built-in transformer LED bar glow
    final pulse = 0.68 + 0.32 * math.sin(progress * 2 * math.pi * 2);
    final barGlow = Paint()
      ..color = cyanColor.withAlpha((pulse * (onLoad ? 210 : 130)).round())
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final barCore = Paint()
      ..color = Colors.white.withAlpha((pulse * 225).round())
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final b1 = Offset(w * 0.75, h * 0.634);
    final b2 = Offset(w * 0.955, h * 0.639);
    canvas.drawLine(b1, b2, barGlow);
    canvas.drawLine(b1, b2, barCore);

    // 3. Transformer output terminal port glow
    final portCenter = Offset(w * 0.67, h * 0.852);
    final portGlow = Paint()
      ..color = cyanColor.withAlpha((pulse * (onLoad ? 190 : 95)).round())
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(portCenter, onLoad ? 7.5 : 4.5, portGlow);
  }

  Offset _quadBezier(Offset p0, Offset p1, Offset p2, double t) {
    final u = 1.0 - t;
    return Offset(
      u * u * p0.dx + 2 * u * t * p1.dx + t * t * p2.dx,
      u * u * p0.dy + 2 * u * t * p1.dy + t * t * p2.dy,
    );
  }

  @override
  bool shouldRepaint(covariant _MainsLiveOverlayPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.onLoad != onLoad;
}

class _FeederDropPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _FeederDropPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final linePaint = Paint()
      ..color = color.withAlpha(115)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), linePaint);

    final y = (progress * 2.0 % 1.0) * size.height;
    final dotGlow = Paint()
      ..color = color.withAlpha(220)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(Offset(cx, y), 3.4, dotGlow);
    canvas.drawCircle(Offset(cx, y), 1.6, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _FeederDropPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Symmetrical Wide-Conduit 3-Node Power Flow Bus with Animated AMF Contactor Blades
class ObsidianPowerFlowBus extends StatefulWidget {
  final ControllerTelemetry telemetry;
  final LoadSource activeStudioSource;
  final ValueChanged<LoadSource> onSelectSource;

  const ObsidianPowerFlowBus({
    super.key,
    required this.telemetry,
    required this.activeStudioSource,
    required this.onSelectSource,
  });

  @override
  State<ObsidianPowerFlowBus> createState() => _ObsidianPowerFlowBusState();
}

class _ObsidianPowerFlowBusState extends State<ObsidianPowerFlowBus>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    final t = widget.telemetry;

    final mainsOnLoad = t.connected && t.loadSource == LoadSource.mains;
    final dgOnLoad = t.connected && t.loadSource == LoadSource.dg;
    final mainsPresent = t.connected && (t.mainsPresent || t.mainsVoltage > 160);
    final dgPresent = t.connected && (t.dgPresent || t.dgVoltage > 160);

    final loadColor = mainsOnLoad
        ? p.info
        : dgOnLoad
            ? p.ok
            : t.engineState == EngineState.fault
                ? p.danger
                : t.engineState == EngineState.cranking
                    ? p.warning
                    : p.muted;

    final loadTag = !t.connected
        ? 'OFFLINE'
        : mainsOnLoad
            ? 'MAINS LIVE'
            : dgOnLoad
                ? 'DG LIVE'
                : t.engineState == EngineState.cranking
                    ? 'CRANKING'
                    : 'NO LOAD';

    return ObsidianChassisCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      borderRadius: 22,
      child: Column(
        children: [
          Row(
            children: [
              // Left Node: MAINS
              _SourceNodeButton(
                selected: widget.activeStudioSource == LoadSource.mains,
                active: mainsOnLoad,
                present: mainsPresent,
                accentColor: p.info,
                onTap: () => widget.onSelectSource(LoadSource.mains),
                icon: MainsTowerIcon(
                  size: 20,
                  color: mainsOnLoad || mainsPresent ? p.info : p.muted,
                ),
              ),

              // Left Conduit + AMF Mains Contactor Blade
              Expanded(
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (_, __) => CustomPaint(
                    size: const Size(double.infinity, 34),
                    painter: _ConduitContactorPainter(
                      progress: _ctrl.value,
                      closed: mainsOnLoad,
                      flowLeftToRight: true,
                      activeColor: p.info,
                      idleColor: p.borderStrong,
                    ),
                  ),
                ),
              ),

              // Center Node: LOAD HUB
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.wellBg,
                  border: Border.all(
                    color: (mainsOnLoad || dgOnLoad)
                        ? loadColor.withAlpha(205)
                        : p.borderStrong,
                    width: 1.8,
                  ),
                  boxShadow: (mainsOnLoad || dgOnLoad)
                      ? [
                          BoxShadow(
                            color: loadColor.withAlpha(65),
                            blurRadius: 16,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: LoadFacilityIcon(size: 22, color: loadColor),
                ),
              ),

              // Right Conduit + AMF DG Contactor Blade
              Expanded(
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (_, __) => CustomPaint(
                    size: const Size(double.infinity, 34),
                    painter: _ConduitContactorPainter(
                      progress: _ctrl.value,
                      closed: dgOnLoad,
                      flowLeftToRight: false,
                      activeColor: p.ok,
                      idleColor: p.borderStrong,
                    ),
                  ),
                ),
              ),

              // Right Node: DG GEN
              _SourceNodeButton(
                selected: widget.activeStudioSource == LoadSource.dg,
                active: dgOnLoad,
                present: dgPresent,
                accentColor: p.ok,
                onTap: () => widget.onSelectSource(LoadSource.dg),
                icon: DgCanopyIcon(
                  size: 20,
                  color: dgOnLoad || dgPresent ? p.ok : p.muted,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Zero-wrap aligned captions below the 3 nodes
          Row(
            children: [
              SizedBox(
                width: 72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mains',
                      maxLines: 1,
                      style: p.bodyStyle(size: 10.5, color: p.muted),
                    ),
                    Text(
                      '${t.mainsVoltage} V',
                      maxLines: 1,
                      style: p.monoStyle(
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: mainsOnLoad || mainsPresent ? p.text : p.textSec,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      loadTag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: p.monoStyle(
                        size: 10,
                        weight: FontWeight.w700,
                        color: loadColor,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 72,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'DG Gen',
                      maxLines: 1,
                      style: p.bodyStyle(size: 10.5, color: p.muted),
                    ),
                    Text(
                      '${t.dgVoltage} V',
                      maxLines: 1,
                      style: p.monoStyle(
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: dgOnLoad || dgPresent ? p.text : p.textSec,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SourceNodeButton extends StatelessWidget {
  final bool selected;
  final bool active;
  final bool present;
  final Color accentColor;
  final VoidCallback onTap;
  final Widget icon;

  const _SourceNodeButton({
    required this.selected,
    required this.active,
    required this.present,
    required this.accentColor,
    required this.onTap,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final p = ZynvoPalette.of(context);
    return GestureDetector(
      onTap: () {
        ZynvoHaptics.select();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: p.wellBg,
          border: Border.all(
            color: active
                ? accentColor
                : selected
                    ? accentColor.withAlpha(140)
                    : present
                        ? accentColor.withAlpha(85)
                        : p.border,
            width: active || selected ? 1.6 : 1.0,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: accentColor.withAlpha(55),
                    blurRadius: 12,
                  ),
                ]
              : null,
        ),
        child: Center(child: icon),
      ),
    );
  }
}

class _ConduitContactorPainter extends CustomPainter {
  final double progress;
  final bool closed;
  final bool flowLeftToRight;
  final Color activeColor;
  final Color idleColor;

  const _ConduitContactorPainter({
    required this.progress,
    required this.closed,
    required this.flowLeftToRight,
    required this.activeColor,
    required this.idleColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final w = size.width;
    final contactLeft = w * 0.34;
    final contactRight = w * 0.66;

    final trackColor = closed ? activeColor.withAlpha(145) : idleColor;
    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = closed ? 2.2 : 1.4
      ..strokeCap = StrokeCap.round;

    // Left and right static bus segments
    canvas.drawLine(Offset(3, y), Offset(contactLeft, y), trackPaint);
    canvas.drawLine(Offset(contactRight, y), Offset(w - 3, y), trackPaint);

    // Contactor terminal studs
    final studPaint = Paint()..color = closed ? activeColor : idleColor;
    canvas.drawCircle(Offset(contactLeft, y), 2.4, studPaint);
    canvas.drawCircle(Offset(contactRight, y), 2.4, studPaint);

    // Physical AMF Contactor Switch Blade (flat when CLOSED, tilted 32 deg when OPEN)
    final bladePaint = Paint()
      ..color = closed ? activeColor : idleColor
      ..strokeWidth = closed ? 2.6 : 1.8
      ..strokeCap = StrokeCap.round;

    if (closed) {
      canvas.drawLine(Offset(contactLeft, y), Offset(contactRight, y), bladePaint);

      // Animated high-voltage energy pulses gliding along closed conduit
      for (int i = 0; i < 3; i++) {
        final rawT = (progress + i / 3.0) % 1.0;
        final x = flowLeftToRight ? (4 + rawT * (w - 8)) : (w - 4 - rawT * (w - 8));
        final glow = Paint()
          ..color = activeColor.withAlpha(210)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
        canvas.drawCircle(Offset(x, y), 3.4, glow);
        canvas.drawCircle(Offset(x, y), 1.5, Paint()..color = Colors.white);
      }
    } else {
      final bladeLen = contactRight - contactLeft;
      const angle = -32 * math.pi / 180;
      final tip = Offset(
        contactLeft + math.cos(angle) * bladeLen,
        y + math.sin(angle) * bladeLen,
      );
      canvas.drawLine(Offset(contactLeft, y), tip, bladePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConduitContactorPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.closed != closed ||
      oldDelegate.activeColor != activeColor;
}
