/// Shared look for the game's menus: neon colours, glass panels, glowing buttons and the
/// animated storm-and-volcano backdrop.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

abstract final class Neon {
  static const cyan = Color(0xFF3DFCE0);
  static const teal = Color(0xFF14B8A6);
  static const violet = Color(0xFF8B5CF6);
  static const magenta = Color(0xFFE040FB);
  static const amber = Color(0xFFFFC14D);
  static const ink = Color(0xFF040E16);
  static const glass = Color(0x2212344A);
  static const edge = Color(0x3365F0E0);
}

/// A frosted, glowing panel.
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.padding, this.margin, this.glow = Neon.cyan});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [glow.withValues(alpha: 0.10), Neon.glass, Colors.black.withValues(alpha: 0.35)],
        ),
        border: Border.all(color: glow.withValues(alpha: 0.28)),
        boxShadow: [BoxShadow(color: glow.withValues(alpha: 0.12), blurRadius: 40, spreadRadius: -6)],
      ),
      child: child,
    );
  }
}

/// A gradient button with a neon glow that brightens on hover.

class GlowButton extends StatefulWidget {
  const GlowButton({
    super.key,
    required this.label,
    required this.icon,
    required this.colors,
    this.onTap,
    this.big = false,
  });

  final String label;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback? onTap;
  final bool big;

  @override
  State<GlowButton> createState() => _GlowButtonState();
}

class _GlowButtonState extends State<GlowButton> {
  bool hover = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final colors = on ? widget.colors : [Colors.white12, Colors.white10];
    return MouseRegion(
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: AnimatedScale(
        scale: hover && on ? 1.04 : 1,
        duration: const Duration(milliseconds: 160),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(colors: colors),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: widget.colors.last.withValues(alpha: hover ? 0.65 : 0.35),
                      blurRadius: hover ? 30 : 18,
                      spreadRadius: hover ? 1 : -2,
                    ),
                  ]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: widget.onTap,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.big ? 28 : 22, vertical: widget.big ? 18 : 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(widget.icon, color: on ? Neon.ink : Colors.white38, size: widget.big ? 24 : 20),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        widget.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: on ? Neon.ink : Colors.white38,
                          fontWeight: FontWeight.w800,
                          fontSize: widget.big ? 18 : 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades and lifts its child in, one beat after the one before it.
class Rise extends StatelessWidget {
  const Rise({required this.order, required this.child});

  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + order * 120),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 24 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}

/// The animated world behind every menu: a storm over the sea on one side, a live volcano
/// on the other — the two disasters that shape the island.
class StormBackdrop extends StatefulWidget {
  const StormBackdrop({super.key, this.animation});

  /// Drive it from an existing loop; otherwise it runs its own.
  final Animation<double>? animation;

  @override
  State<StormBackdrop> createState() => _StormBackdropState();
}

class _StormBackdropState extends State<StormBackdrop> with SingleTickerProviderStateMixin {
  AnimationController? _own;

  Animation<double> get _t =>
      widget.animation ?? (_own ??= AnimationController(vsync: this, duration: _loop)..repeat());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _StormPainter(_t), size: Size.infinite),
  );
}

const _loop = Duration(seconds: 14);

/// Storm on the left (rain, lightning), volcano on the right (lava, embers, smoke), waves in front.
class _StormPainter extends CustomPainter {
  _StormPainter(this.t) : super(repaint: t);

  final Animation<double> t;

  static double _hash(int i) {
    final x = math.sin(i * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  static const _lava = Color(0xFFFF6A1A);
  static const _magma = Color(0xFFFFB347);

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final a = v * math.pi * 2;
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    // Sky: storm-blue on the left, ash-red towards the volcano.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1E33), Color(0xFF0A1622), Color(0xFF1A0E14)],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );

    void blob(Offset c, double r, Color col) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [col, col.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    // Eruptions: two per loop, each a short surge of light and embers.
    double surge(double at) {
      final d = (v - at) % 1;
      return d < 0.12 ? math.sin(d / 0.12 * math.pi) : 0;
    }

    final erupt = math.max(surge(0.40), surge(0.88));
    final pulse = 0.5 + 0.5 * math.sin(a * 5);

    blob(Offset(w * (0.18 + 0.06 * math.sin(a)), h * 0.18), w * 0.45, Neon.teal.withValues(alpha: 0.15));
    blob(Offset(w * (0.5 + 0.05 * math.cos(a)), h * 0.05), w * 0.3, Neon.violet.withValues(alpha: 0.10));

    // The volcano stands on the right of the horizon.
    final narrow = w < 700;
    final cx = w * (narrow ? 0.80 : 0.86);
    final base = h * 0.88;
    final peak = h * (narrow ? 0.56 : 0.40);
    final half = w * (narrow ? 0.45 : 0.30);
    final crater = w * (narrow ? 0.07 : 0.045);
    final top = Offset(cx, peak);

    // Red glow of the sky above it.
    blob(top, w * (0.32 + 0.06 * erupt), _lava.withValues(alpha: 0.20 + 0.18 * erupt + 0.04 * pulse));
    blob(top.translate(0, -h * 0.12), w * 0.18, _magma.withValues(alpha: 0.06 + 0.12 * erupt));

    // Lightning over the sea (left side), drawn behind the volcano.
    for (final at in const [0.18, 0.66]) {
      final d = v - at;
      if (d >= 0 && d < 0.035) {
        final fade = 1 - d / 0.035;
        final flicker = (d * 400).floor().isEven ? 1.0 : 0.55;
        canvas.drawRect(rect, Paint()..color = const Color(0xFFBFD9FF).withValues(alpha: 0.09 * fade * flicker));
        final seedBase = (at * 1000).round();
        var p = Offset(w * (0.08 + 0.42 * _hash(seedBase)), 0);
        final path = Path()..moveTo(p.dx, p.dy);
        const steps = 12;
        for (var i = 1; i <= steps; i++) {
          p = Offset(p.dx + (_hash(seedBase + i) - 0.5) * 70, h * 0.6 * i / steps);
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..color = Neon.cyan.withValues(alpha: 0.25 * fade)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = Colors.white.withValues(alpha: 0.9 * fade * flicker),
        );
      }
    }

    // Smoke and ash rising from the crater, leaning with the wind.
    for (var i = 0; i < 14; i++) {
      final life = (_hash(i + 40) + v * (0.8 + 0.4 * _hash(i + 41))) % 1;
      final c = top.translate(-w * 0.12 * life + math.sin(a + i) * 10, -h * 0.42 * life);
      final r = crater * (0.8 + 3.2 * life);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = Color.lerp(
            const Color(0xFF5A3A3A),
            const Color(0xFF26303A),
            life,
          )!.withValues(alpha: 0.22 * (1 - life))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.5),
      );
    }

    // The mountain.
    final mountain = Path()
      ..moveTo(cx - half, base)
      ..quadraticBezierTo(cx - half * 0.35, base - (base - peak) * 0.35, cx - crater, peak)
      ..lineTo(cx - crater * 0.4, peak + crater * 0.25)
      ..lineTo(cx + crater * 0.4, peak + crater * 0.25)
      ..lineTo(cx + crater, peak)
      ..quadraticBezierTo(cx + half * 0.35, base - (base - peak) * 0.35, cx + half, base)
      ..close();
    canvas.drawPath(
      mountain,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFF8C3A26), const Color(0xFF4A1E1E), const Color(0xFF1A0E14)],
        ).createShader(Rect.fromLTRB(cx - half, peak, cx + half, base)),
    );
    // Rim light from the lava.
    canvas.drawPath(
      mountain,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = _lava.withValues(alpha: 0.45 + 0.35 * erupt)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    // Lava streams running down the slopes, with light flowing along them.
    canvas.save();
    canvas.clipPath(mountain);
    for (var k = 0; k < 3; k++) {
      final side = k == 1 ? 1.0 : -1.0;
      final spread = [0.55, 0.62, 0.25][k];
      final start = Offset(cx + side * crater * 0.4 * (k == 2 ? 0.2 : 1), peak + crater * 0.2);
      final end = Offset(cx + side * half * spread, base - (base - peak) * [0.08, 0.15, 0.3][k]);
      final ctrl = Offset((start.dx + end.dx) / 2 + side * 8 * math.sin(k * 2.0), (start.dy + end.dy) / 2);
      final stream = Path()
        ..moveTo(start.dx, start.dy)
        ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);
      canvas.drawPath(
        stream,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..color = _lava.withValues(alpha: 0.30 + 0.25 * erupt)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      final flow = (v * 3 + k * 0.3) % 1;
      canvas.drawPath(
        stream,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_magma, _lava, _magma, _lava.withValues(alpha: 0.3)],
            stops: [0, flow * 0.8, flow * 0.8 + 0.1, 1],
          ).createShader(Rect.fromPoints(start, end).inflate(4)),
      );
    }

    canvas.restore();

    // The crater's glow.
    blob(top.translate(0, crater * 0.2), crater * (2.2 + 1.5 * erupt), _magma.withValues(alpha: 0.55 + 0.35 * erupt));

    // Embers flung up, arcing and fading; many more during an eruption.
    final embers = 26 + (50 * erupt).round();
    for (var i = 0; i < embers; i++) {
      final speed = 0.9 + 0.8 * _hash(i + 60);
      final life = (_hash(i + 61) + v * 4 * speed) % 1;
      final dir = (_hash(i + 62) - 0.5) * 2;
      final height = h * (0.12 + 0.18 * _hash(i + 63)) * (1 + erupt);
      final x = cx + dir * w * 0.08 * life;
      final y = peak - height * (2 * life - life * life * 1.3);
      final glow = (1 - life);
      final col = Color.lerp(_magma, _lava, life)!;
      canvas.drawCircle(
        Offset(x, y),
        1.2 + 1.6 * _hash(i + 64),
        Paint()
          ..color = col.withValues(alpha: 0.9 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      );
    }

    // Rain, thinning out over the volcano.
    final rain = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    const drops = 140;
    for (var i = 0; i < drops; i++) {
      final speed = 3 + 3 * _hash(i + 7);
      final len = 10 + 18 * _hash(i + 11);
      final x0 = _hash(i) * (w + 200) - 100;
      final y = ((_hash(i + 3) + v * speed) % 1) * (h + len) - len;
      final x = x0 + y * 0.18;
      final nearFire = ((x - cx).abs() / (half + 1)).clamp(0.0, 1.0);
      rain.color = Colors.white.withValues(alpha: (0.05 + 0.10 * _hash(i + 5)) * (0.25 + 0.75 * nearFire));
      canvas.drawLine(Offset(x, y), Offset(x + len * 0.18, y + len), rain);
    }

    // Waves rolling along the bottom, lit orange near the volcano.
    for (var layer = 0; layer < 3; layer++) {
      final y0 = h * (0.86 + layer * 0.05);
      final amp = 10.0 + layer * 4;
      final path = Path()..moveTo(0, h);
      for (double x = 0; x <= w + 10; x += 10) {
        final y =
            y0 +
            amp * math.sin(x / (140 + layer * 40) + a * (layer.isEven ? 1 : -1) * (1 + layer)) +
            amp * 0.5 * math.sin(x / 60 + a * 2);
        path.lineTo(x, y);
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Color.lerp(const Color(0xFF0C4A5E), Neon.ink, layer / 2.5)!.withValues(alpha: 0.6),
              Color.lerp(const Color(0xFF0C4A5E), Neon.ink, layer / 2.5)!.withValues(alpha: 0.6),
              Color.lerp(const Color(0xFF5A2410), Neon.ink, layer / 2.5)!.withValues(alpha: 0.6 + 0.1 * erupt),
            ],
            stops: const [0, 0.55, 1],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_StormPainter old) => false;
}
