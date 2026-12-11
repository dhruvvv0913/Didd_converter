/// The island, drawn from the rules engine's state, and taps on it.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../isles/isles.dart';
import 'look.dart';

const _sqrt3 = 1.7320508075688772;

/// Where hexes, corners and sides sit on screen.
class BoardLayout {
  BoardLayout(Size size)
    : unit = math.min(size.width / (5 * _sqrt3 + 2.4), size.height / 10.4),
      center = size.center(Offset.zero);

  /// The distance from a hex's centre to its corners.
  final double unit;
  final Offset center;

  Offset hex(Hex h) => center + Offset(unit * _sqrt3 * (h.q + h.r / 2), unit * 1.5 * h.r);
  Offset corner(Vertex v) => (hex(v.a) + hex(v.b) + hex(v.c)) / 3;
  Offset side(Edge e) => (hex(e.a) + hex(e.b)) / 2;
  List<Offset> outline(Hex h) => [for (final v in h.corners) corner(v)];
}

/// What can be tapped right now, and the label to show on each tappable tile.
class BoardTargets {
  const BoardTargets({this.corners = const {}, this.sides = const {}, this.tiles = const {}});
  static const none = BoardTargets();

  final Set<Vertex> corners;
  final Set<Edge> sides;
  final Map<Hex, String> tiles;
}

class IslesBoard extends StatelessWidget {
  const IslesBoard({
    super.key,
    required this.game,
    required this.version,
    this.targets = BoardTargets.none,
    this.onCorner,
    this.onSide,
    this.onTile,
  });

  final Game game;

  /// Changes whenever [game] does, so the board repaints.
  final int version;
  final BoardTargets targets;
  final ValueChanged<Vertex>? onCorner;
  final ValueChanged<Edge>? onSide;
  final ValueChanged<Hex>? onTile;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final layout = BoardLayout(size);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _tap(layout, d.localPosition),
          child: CustomPaint(size: size, painter: _BoardPainter(game, version, targets, layout)),
        );
      },
    );
  }

  void _tap(BoardLayout l, Offset at) {
    T? nearest<T>(Iterable<T> items, Offset Function(T) pos, double reach) {
      T? best;
      var bestD = reach;
      for (final i in items) {
        final d = (pos(i) - at).distance;
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      return best;
    }

    if (nearest(targets.corners, l.corner, l.unit * 0.5) case final v?) return onCorner?.call(v);
    if (nearest(targets.sides, l.side, l.unit * 0.45) case final e?) return onSide?.call(e);
    if (nearest(targets.tiles.keys, l.hex, l.unit * 0.9) case final h?) return onTile?.call(h);
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.g, this.version, this.targets, this.l);

  final Game g;
  final int version;
  final BoardTargets targets;
  final BoardLayout l;

  double get u => l.unit;

  @override
  void paint(Canvas canvas, Size size) {
    _sea(canvas);
    for (final h in g.harbours) {
      _harbour(canvas, h);
    }
    for (final t in g.tiles.values) {
      _tile(canvas, t);
    }
    _warning(canvas);
    _totem(canvas);
    for (final MapEntry(key: e, value: p) in g.tunnels.entries) {
      _tunnel(canvas, e, Look.player(p));
    }
    for (final MapEntry(key: v, value: b) in g.buildings.entries) {
      _building(canvas, l.corner(v), b);
    }
    _targets(canvas);
  }

  Path _path(List<Offset> pts) => Path()..addPolygon(pts, true);

  void _sea(Canvas c) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.04);
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke;
    for (final h in Hex.disc(Rules.islandRadius + 1)) {
      if (g.tiles.containsKey(h)) continue;
      final p = _path(l.outline(h));
      c
        ..drawPath(p, paint)
        ..drawPath(p, line);
    }
  }

  void _tile(Canvas c, Tile t) {
    final centre = l.hex(t.hex);
    final shape = _path(l.outline(t.hex));
    final base = Look.terrain(t.terrain);
    c.drawPath(
      shape,
      Paint()
        ..shader = RadialGradient(
          colors: [Color.lerp(base, Colors.white, 0.18)!, base],
        ).createShader(Rect.fromCircle(center: centre, radius: u)),
    );
    c.drawPath(
      shape,
      Paint()
        ..color = const Color(0xFF0D2230)
        ..style = PaintingStyle.stroke
        ..strokeWidth = u * 0.06,
    );
    _icon(c, Look.terrainIcon(t.terrain), centre - Offset(0, u * 0.5), u * 0.36, Colors.white.withValues(alpha: 0.75));

    if (t.number case final n?) {
      final at = centre + Offset(0, u * 0.08);
      c.drawCircle(at, u * 0.3, Paint()..color = const Color(0xFFF5ECD7));
      final hot = n == 6 || n == 8;
      final ink = hot ? const Color(0xFFC62828) : const Color(0xFF263238);
      _text(c, '$n', at - Offset(0, u * 0.05), u * 0.27, ink);
      final pips = Rules.pips(n);
      for (var i = 0; i < pips; i++) {
        c.drawCircle(at + Offset((i - (pips - 1) / 2) * u * 0.07, u * 0.17), u * 0.022, Paint()..color = ink);
      }
    }

    // A disaster's pattern: dimmed while it makes nothing, gilded while it makes double.
    final effect = t.activeEffect(g.round);
    if (effect != null && t.terrain.resource != null) {
      final m = t.multiplier(g.round);
      if (m == 0) {
        c.drawPath(shape, Paint()..color = Colors.black.withValues(alpha: 0.55));
        _badge(c, centre + Offset(0, u * 0.08), '×0', Colors.white, Colors.black87);
      } else if (m == 2) {
        c.drawPath(
          shape,
          Paint()
            ..color = const Color(0xFFFFD740)
            ..style = PaintingStyle.stroke
            ..strokeWidth = u * 0.09,
        );
        _badge(c, centre + Offset(u * 0.42, -u * 0.18), '×2', Colors.black, const Color(0xFFFFD740));
      }
      _strip(c, centre + Offset(0, u * 0.6), effect);
    }
  }

  /// The disaster pattern's 5 boxes, the current round's one outlined.
  void _strip(Canvas c, Offset at, TileEffect e) {
    final w = u * 0.13, gap = u * 0.03;
    final boxes = e.pattern.boxes;
    final start = at.dx - (boxes.length * w + (boxes.length - 1) * gap) / 2;
    final now = g.round - e.start;
    _icon(c, Look.eventIcon(e.cause), Offset(start - w * 0.8, at.dy), w * 1.2, Look.event(e.cause));
    for (var i = 0; i < boxes.length; i++) {
      final r = Rect.fromLTWH(start + i * (w + gap), at.dy - w / 2, w, w);
      final colour = switch (boxes[i]) {
        0 => const Color(0xFF4E1A1A),
        2 => const Color(0xFFFFD740),
        _ => Colors.white70,
      };
      c.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(w * 0.2)),
        Paint()..color = colour.withValues(alpha: i < now ? 0.35 : 1),
      );
      if (i == now) {
        c.drawRRect(
          RRect.fromRectAndRadius(r.inflate(w * 0.12), Radius.circular(w * 0.25)),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.18,
        );
      }
    }
  }

  /// The tiles the announced event will hit next round.
  void _warning(Canvas c) {
    final next = g.next;
    if (next == null || next.kind == EventKind.apocalypse) return;
    final colour = Look.event(next.kind);
    for (final h in g.nextTiles) {
      final centre = l.hex(h);
      final inner = [for (final p in l.outline(h)) centre + (p - centre) * 0.86];
      c.drawPath(
        _path(inner),
        Paint()
          ..color = colour
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.07,
      );
      c.drawPath(_path(inner), Paint()..color = colour.withValues(alpha: 0.14));
    }
    if (next.crater case final crater?) {
      final at = l.hex(crater) + Offset(u * 0.45, -u * 0.42);
      c.drawCircle(at, u * 0.2, Paint()..color = Colors.black87);
      _icon(c, Icons.volcano, at, u * 0.3, colour);
    }
  }

  /// The totem: a tall marker on the tile the next Flood or Volcano also hits.
  void _totem(Canvas c) {
    final h = g.totem;
    if (h == null) return;
    final at = l.hex(h) + Offset(-u * 0.48, -u * 0.36);
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: u * 0.26, height: u * 0.5),
      Radius.circular(u * 0.07),
    );
    c
      ..drawRRect(body.inflate(u * 0.03), Paint()..color = Colors.black87)
      ..drawRRect(body, Paint()..color = const Color(0xFF8D6E63))
      ..drawRRect(
        body,
        Paint()
          ..color = const Color(0xFFFFE082)
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.035,
      );
    for (final dy in [-0.13, 0.05]) {
      final eye = at + Offset(0, u * dy);
      c
        ..drawCircle(eye + Offset(-u * 0.055, 0), u * 0.03, Paint()..color = const Color(0xFFFFE082))
        ..drawCircle(eye + Offset(u * 0.055, 0), u * 0.03, Paint()..color = const Color(0xFFFFE082));
    }
  }

  void _harbour(Canvas c, Harbour h) {
    final land = h.land(g.tiles);
    final sea = h.side.a == land ? h.side.b : h.side.a;
    final mid = l.side(h.side);
    final at = mid + (l.hex(sea) - mid) * 0.5;
    final pier = Paint()
      ..color = const Color(0xFFBCAAA4)
      ..strokeWidth = u * 0.06
      ..strokeCap = StrokeCap.round;
    for (final v in h.side.ends) {
      c.drawLine(l.corner(v) + (at - l.corner(v)) * 0.25, at, pier);
    }
    c.drawCircle(at, u * 0.25, Paint()..color = const Color(0xFFF5ECD7));
    c.drawCircle(
      at,
      u * 0.25,
      Paint()
        ..color = const Color(0xFF5D4037)
        ..style = PaintingStyle.stroke
        ..strokeWidth = u * 0.04,
    );
    if (h.resource case final r?) {
      _icon(
        c,
        Look.resourceIcon(r),
        at - Offset(0, u * 0.07),
        u * 0.22,
        Color.lerp(Look.resource(r), Colors.black, 0.35)!,
      );
      _text(c, '2:1', at + Offset(0, u * 0.12), u * 0.12, const Color(0xFF3E2723));
    } else {
      _text(c, '3:1', at, u * 0.17, const Color(0xFF3E2723));
    }
  }

  void _tunnel(Canvas c, Edge e, Color colour) {
    final ends = e.ends;
    final a = l.corner(ends[0]), b = l.corner(ends[1]);
    final from = a + (b - a) * 0.14, to = b + (a - b) * 0.14;
    c
      ..drawLine(
        from,
        to,
        Paint()
          ..color = Colors.black87
          ..strokeWidth = u * 0.2
          ..strokeCap = StrokeCap.round,
      )
      ..drawLine(
        from,
        to,
        Paint()
          ..color = colour
          ..strokeWidth = u * 0.12
          ..strokeCap = StrokeCap.round,
      );
  }

  void _building(Canvas c, Offset at, Building b) {
    final colour = Look.player(b.owner);
    final border = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.05;
    if (b.stronghold) {
      c
        ..drawCircle(at, u * 0.27, Paint()..color = Colors.black54)
        ..drawCircle(at, u * 0.24, Paint()..color = colour)
        ..drawCircle(at, u * 0.24, border);
      _icon(c, Icons.castle, at, u * 0.3, Colors.white);
      if (b.home) {
        final tag = at + Offset(u * 0.2, -u * 0.2);
        c
          ..drawCircle(tag, u * 0.11, Paint()..color = Colors.white)
          ..drawCircle(tag, u * 0.08, Paint()..color = colour);
        _text(c, 'H', tag, u * 0.11, Colors.white);
      }
    } else {
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: at, width: u * 0.34, height: u * 0.34),
        Radius.circular(u * 0.06),
      );
      c
        ..drawRRect(r.inflate(u * 0.03), Paint()..color = Colors.black54)
        ..drawRRect(r, Paint()..color = colour)
        ..drawRRect(r, border);
      if (b.home) _text(c, 'H', at, u * 0.2, Colors.white);
    }
  }

  void _targets(Canvas c) {
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.04;
    for (final v in targets.corners) {
      final at = l.corner(v);
      c
        ..drawCircle(at, u * 0.16, Paint()..color = Colors.white.withValues(alpha: 0.45))
        ..drawCircle(at, u * 0.16, ring);
    }
    for (final e in targets.sides) {
      final ends = e.ends;
      final a = l.corner(ends[0]), b = l.corner(ends[1]);
      c.drawLine(
        a + (b - a) * 0.2,
        b + (a - b) * 0.2,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.7)
          ..strokeWidth = u * 0.1
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final MapEntry(key: h, value: label) in targets.tiles.entries) {
      final centre = l.hex(h);
      final inner = [for (final p in l.outline(h)) centre + (p - centre) * 0.92];
      c.drawPath(
        _path(inner),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = u * 0.07,
      );
      _badge(c, centre - Offset(0, u * 0.2), label, Colors.black, Colors.white);
    }
  }

  void _badge(Canvas c, Offset at, String text, Color ink, Color fill) {
    final tp = _painter(text, u * 0.2, ink);
    final r = RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: tp.width + u * 0.16, height: tp.height + u * 0.08),
      Radius.circular(u * 0.1),
    );
    c.drawRRect(r, Paint()..color = fill);
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  TextPainter _painter(
    String text,
    double size,
    Color colour, {
    String? family,
    String? package,
    FontWeight weight = FontWeight.w700,
  }) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: size,
        color: colour,
        fontWeight: weight,
        fontFamily: family,
        package: package,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas c, String text, Offset at, double size, Color colour) {
    final tp = _painter(text, size, colour);
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  void _icon(Canvas c, IconData icon, Offset at, double size, Color colour) {
    final tp = _painter(
      String.fromCharCode(icon.codePoint),
      size,
      colour,
      family: icon.fontFamily,
      package: icon.fontPackage,
      weight: FontWeight.normal,
    );
    tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_BoardPainter old) => old.version != version || old.targets != targets || old.l.unit != l.unit;
}
