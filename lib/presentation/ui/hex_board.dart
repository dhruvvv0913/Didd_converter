import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/game_core.dart';
import '../../core/prefs.dart';
import 'style.dart';

/// What the board should emphasise right now.
class BoardMarks {
  const BoardMarks({
    this.highlights = const {},
    this.selected,
    this.queued = const {},
    this.flash = const {},
    this.flashLevel = 0,
  });

  /// Tiles the player can pick (placement, Gust...).
  final Set<Hex> highlights;
  final Hex? selected;

  /// Tiles targeted by orders the player has queued.
  final Set<Hex> queued;

  /// Tiles that were just hurt (a strike), drawn pulsing red at [flashLevel] (0..1).
  final Set<Hex> flash;
  final double flashLevel;
}

/// The island, drawn with a CustomPainter. Pinch or scroll to zoom, drag to pan, tap a tile.
class HexBoard extends StatelessWidget {
  const HexBoard({super.key, required this.state, this.marks = const BoardMarks(), this.onTap});

  final GameState state;
  final BoardMarks marks;
  final ValueChanged<Hex>? onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final area = Size(box.maxWidth, box.maxHeight);
      final layout = BoardLayout.fit(state, area);
      return ClipRect(
        child: InteractiveViewer(
          minScale: 0.7,
          maxScale: 4,
          boundaryMargin: const EdgeInsets.all(120),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: onTap == null
                ? null
                : (d) {
                    final h = layout.hexAt(d.localPosition);
                    if (state.tiles.containsKey(h)) onTap!(h);
                  },
            child: ValueListenableBuilder<bool>(
              valueListenable: Prefs.boardLetters,
              builder: (context, letters, _) => CustomPaint(
                size: area,
                painter: _BoardPainter(state, marks, layout, letters ? playerInitials(state.players.map((p) => p.name).toList()) : null),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// Converts between hex coordinates and screen pixels (pointy-top hexes).
class BoardLayout {
  BoardLayout(this.size, this.origin);

  factory BoardLayout.fit(GameState s, Size area) {
    final hexes = <Hex>{...s.tiles.keys, for (final h in s.tiles.keys) ...h.neighbors};
    var minX = double.infinity, maxX = -double.infinity, minY = double.infinity, maxY = -double.infinity;
    for (final h in hexes) {
      final x = _sqrt3 * (h.q + h.r / 2);
      final y = 1.5 * h.r;
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    final w = (maxX - minX) + _sqrt3;
    final h = (maxY - minY) + 2;
    final size = math.max(4.0, math.min(area.width / w, area.height / h));
    final origin = Offset(
      area.width / 2 - size * (minX + maxX) / 2,
      area.height / 2 - size * (minY + maxY) / 2,
    );
    return BoardLayout(size, origin);
  }

  static const double _sqrt3 = 1.7320508075688772;

  /// Distance from a hex's centre to its corners, in pixels.
  final double size;
  final Offset origin;

  Offset center(Hex h) => origin + Offset(size * _sqrt3 * (h.q + h.r / 2), size * 1.5 * h.r);

  Path hexPath(Hex h, {double scale = 1}) {
    final c = center(h);
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final a = (60 * i - 30) * math.pi / 180;
      final p = c + Offset(math.cos(a), math.sin(a)) * size * scale;
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  Hex hexAt(Offset p) {
    final x = (p.dx - origin.dx) / size;
    final y = (p.dy - origin.dy) / size;
    final r = y / 1.5;
    final q = x / _sqrt3 - r / 2;
    final s = -q - r;
    var rq = q.round(), rr = r.round();
    final rs = s.round();
    final dq = (rq - q).abs(), dr = (rr - r).abs(), ds = (rs - s).abs();
    if (dq > dr && dq > ds) {
      rq = -rr - rs;
    } else if (dr > ds) {
      rr = -rq - rs;
    }
    return Hex(rq, rr);
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.s, this.marks, this.l, this.initials);

  final GameState s;
  final BoardMarks marks;
  final BoardLayout l;

  /// Each player's initial, drawn on their buildings; null when the setting is off.
  final List<String>? initials;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Style.sea);
    final ring = <Hex>{
      for (final h in s.tiles.keys)
        for (final n in h.neighbors)
          if (!s.tiles.containsKey(n)) n,
    };
    final wave = Paint()..color = Style.seaLight.withValues(alpha: 0.35);
    for (final h in ring) {
      canvas.drawPath(l.hexPath(h, scale: 0.94), wave);
    }
    final tiles = s.tiles.values.toList()..sort((a, b) => a.hex.compareTo(b.hex));
    for (final t in tiles) {
      _tile(canvas, t);
    }
    _disaster(canvas);
    _marks(canvas);
  }

  void _tile(Canvas c, Tile t) {
    final path = l.hexPath(t.hex, scale: 0.97);
    c.drawPath(path, Paint()..color = Style.terrain(t.terrain));
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black26,
    );
    final center = l.center(t.hex);
    final u = l.size;
    _icon(
      c,
      Style.terrainIcon(t.terrain),
      center + Offset(0, t.hasBuilding ? -u * 0.5 : 0),
      u * (t.hasBuilding ? 0.36 : 0.62),
      Colors.white.withValues(alpha: t.hasBuilding ? 0.6 : 0.4),
    );
    if (t.cracked) {
      final crack = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, u * 0.05)
        ..color = Colors.black54;
      final p = Path()
        ..moveTo(center.dx - u * 0.6, center.dy + u * 0.1)
        ..lineTo(center.dx - u * 0.3, center.dy - u * 0.1)
        ..lineTo(center.dx - u * 0.1, center.dy + u * 0.15)
        ..lineTo(center.dx + u * 0.2, center.dy - u * 0.05)
        ..lineTo(center.dx + u * 0.55, center.dy + u * 0.12);
      c.drawPath(p, crack);
    }
    if (t.smolderRound >= s.round) {
      _icon(c, Icons.whatshot, center + Offset(-u * 0.5, u * 0.45), u * 0.32, Colors.deepOrangeAccent);
    }
    if (t.ruined && !t.hasBuilding) {
      final x = Paint()
        ..strokeWidth = math.max(1.5, u * 0.07)
        ..color = Colors.black54;
      c.drawLine(center + Offset(-u * 0.3, -u * 0.3), center + Offset(u * 0.3, u * 0.3), x);
      c.drawLine(center + Offset(u * 0.3, -u * 0.3), center + Offset(-u * 0.3, u * 0.3), x);
    }
    if (t.fireproof) _icon(c, Icons.shield, center + Offset(u * 0.5, u * 0.45), u * 0.28, Colors.white70);
    if (t.siltRound >= s.round) _icon(c, Icons.water_drop, center + Offset(u * 0.5, -u * 0.45), u * 0.26, Colors.white70);
    if (t.hasBuilding) _building(c, t);
    if (s.observatory == t.hex) {
      _icon(c, Icons.star, center + Offset(u * 0.5, -u * 0.4), u * 0.38, Colors.amberAccent);
    }
  }

  void _building(Canvas c, Tile t) {
    final ctr = l.center(t.hex) + Offset(0, l.size * 0.18);
    final u = l.size * (initials == null ? 0.22 : 0.28); // room for a readable letter
    final fill = Paint()..color = Style.player(t.owner!);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, l.size * 0.05)
      ..color = Colors.white;
    final p = Path();
    switch (t.level) {
      case 1:
        p
          ..moveTo(ctr.dx, ctr.dy - u * 1.2)
          ..lineTo(ctr.dx + u * 1.1, ctr.dy + u * 0.8)
          ..lineTo(ctr.dx - u * 1.1, ctr.dy + u * 0.8);
      case 2:
        p
          ..moveTo(ctr.dx - u, ctr.dy + u * 0.9)
          ..lineTo(ctr.dx - u, ctr.dy - u * 0.2)
          ..lineTo(ctr.dx, ctr.dy - u * 1.2)
          ..lineTo(ctr.dx + u, ctr.dy - u * 0.2)
          ..lineTo(ctr.dx + u, ctr.dy + u * 0.9);
      default:
        p
          ..moveTo(ctr.dx - u * 1.3, ctr.dy + u)
          ..lineTo(ctr.dx - u * 1.3, ctr.dy - u * 1.3)
          ..lineTo(ctr.dx - u * 0.6, ctr.dy - u * 1.3)
          ..lineTo(ctr.dx - u * 0.6, ctr.dy - u * 0.6)
          ..lineTo(ctr.dx + u * 0.6, ctr.dy - u * 0.6)
          ..lineTo(ctr.dx + u * 0.6, ctr.dy - u * 1.3)
          ..lineTo(ctr.dx + u * 1.3, ctr.dy - u * 1.3)
          ..lineTo(ctr.dx + u * 1.3, ctr.dy + u);
    }
    p.close();
    c.drawPath(p, fill);
    c.drawPath(p, edge);
    if (initials case final names?) {
      final label = names[t.owner!];
      final ink = fill.color.computeLuminance() > 0.4 ? Colors.black : Colors.white;
      // The triangle's middle sits low; the wider shapes are centred.
      _text(c, label, ctr + Offset(0, t.level == 1 ? u * 0.25 : u * 0.05), u * (label.length > 1 ? 0.9 : 1.2), ink);
    }
    if (t.stilt) _icon(c, Icons.waves, ctr + Offset(0, u * 1.6), u * 1.3, Colors.white);
  }

  void _disaster(Canvas c) {
    final cur = s.current;
    if (cur != null && cur.targets.isNotEmpty) {
      final type = cur.card.type;
      final defense = s.projects[ProjectType.forDisaster(type)]!;
      final e = math.max(0, cur.card.severity + chainBonus(s, type) + (cur.omen ? 1 : 0) - defense.trueLevel);
      final perPoint = type == DisasterType.cyclone ? 2 : 1;
      final hit = e * perPoint;
      final shown = math.min(cur.targets.length, hit + 2 * perPoint);
      if (type == DisasterType.cyclone) {
        final line = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.size * 0.12
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.25);
        final path = Path()..moveTo(l.center(cur.targets.first).dx, l.center(cur.targets.first).dy);
        for (final h in cur.targets.skip(1)) {
          path.lineTo(l.center(h).dx, l.center(h).dy);
        }
        c.drawPath(path, line);
      }
      for (var i = 0; i < shown; i++) {
        final h = cur.targets[i];
        final certain = i < hit;
        final color = certain ? Colors.redAccent : Colors.orangeAccent.withValues(alpha: 0.75);
        c.drawPath(
          l.hexPath(h, scale: 0.84),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = l.size * (certain ? 0.1 : 0.06)
            ..color = color,
        );
        _text(c, '${i + 1}', l.center(h) + Offset(-l.size * 0.5, -l.size * 0.05), l.size * 0.3, color);
      }
    }
    final lava = s.pendingLava;
    if (lava != null) {
      c.drawPath(
        l.hexPath(lava, scale: 0.84),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.size * 0.08
          ..color = Colors.deepOrange,
      );
      _icon(c, Icons.volcano, l.center(lava) + Offset(l.size * 0.45, l.size * 0.4), l.size * 0.3, Colors.deepOrange);
    }
  }

  void _marks(Canvas c) {
    if (marks.flashLevel > 0) {
      for (final h in marks.flash) {
        final path = l.hexPath(h, scale: 0.96);
        c.drawPath(path, Paint()..color = Colors.redAccent.withValues(alpha: 0.55 * marks.flashLevel));
        c.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = l.size * 0.09
            ..color = Colors.orangeAccent.withValues(alpha: marks.flashLevel),
        );
      }
    }
    for (final h in marks.highlights) {
      final path = l.hexPath(h, scale: 0.9);
      c.drawPath(path, Paint()..color = Colors.yellowAccent.withValues(alpha: 0.22));
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.size * 0.06
          ..color = Colors.yellowAccent,
      );
    }
    for (final h in marks.queued) {
      c.drawPath(
        l.hexPath(h, scale: 0.78),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.size * 0.07
          ..color = Colors.cyanAccent,
      );
    }
    final sel = marks.selected;
    if (sel != null) {
      c.drawPath(
        l.hexPath(sel, scale: 0.95),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.size * 0.1
          ..color = Colors.white,
      );
    }
  }

  // Laid-out glyphs are cached: the board repaints every frame while tiles flash, and laying
  // out the same icon at the same size again is the costliest part of a frame on slow phones.
  static final Map<(String, String?, String?, double, int, bool), TextPainter> _glyphs = {};

  static TextPainter _glyph(String text, String? family, String? package, double size, Color color, {bool bold = false}) {
    final key = (text, family, package, (size * 4).roundToDouble() / 4, color.toARGB32(), bold);
    final cached = _glyphs[key];
    if (cached != null) return cached;
    if (_glyphs.length > 400) {
      for (final tp in _glyphs.values) {
        tp.dispose();
      }
      _glyphs.clear();
    }
    return _glyphs[key] = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          package: package,
          fontSize: key.$4,
          color: color,
          fontWeight: bold ? FontWeight.w800 : null,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  void _icon(Canvas c, IconData icon, Offset center, double size, Color color) {
    final tp = _glyph(String.fromCharCode(icon.codePoint), icon.fontFamily, icon.fontPackage, size, color);
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _text(Canvas c, String text, Offset center, double size, Color color) {
    final tp = _glyph(text, null, null, size, color, bold: true);
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

/// Short labels for players on the map: initials, or two letters (then the seat number) where
/// initials clash. Bots' "(bot)" suffix is ignored.
List<String> playerInitials(List<String> names) {
  final letters = [for (final n in names) n.replaceAll(RegExp(r'[^A-Za-z]'), '')];
  String take(String s, int n) => s.isEmpty ? '' : s[0].toUpperCase() + s.substring(1, math.min(n, s.length)).toLowerCase();
  final out = [for (final l in letters) take(l, 1)];
  for (final width in [2, 0]) {
    final counts = <String, int>{};
    for (final o in out) {
      counts[o] = (counts[o] ?? 0) + 1;
    }
    for (var i = 0; i < out.length; i++) {
      if (out[i].isNotEmpty && counts[out[i]] == 1) continue;
      out[i] = width == 0 ? '${i + 1}' : take(letters[i], width);
    }
  }
  return out;
}

/// Tiles that got worse between two moments of the same match: a building lost or shrunk,
/// land sunk, cracked or ruined. Used to flash the map after a strike. (Terrain that merely
/// changes, like the Ashborn's Controlled Burn, is not harm.)
Set<Hex> hurtTiles(GameState before, GameState after) {
  final out = <Hex>{};
  for (final t in after.tiles.values) {
    final b = before.tiles[t.hex];
    if (b == null) continue;
    final sunk = b.terrain != Terrain.shallows && t.terrain == Terrain.shallows;
    if (t.level < b.level || sunk || (t.cracked && !b.cracked) || (t.ruined && !b.ruined)) {
      out.add(t.hex);
    }
  }
  return out;
}
