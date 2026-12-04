/// A hex tile position in axial coordinates (pointy or flat drawing is up to the UI).
class Hex implements Comparable<Hex> {
  const Hex(this.q, this.r);

  /// Accepts `-0.0` too: in a web build every number is a JavaScript double, and a
  /// rounded or negated 0 can become -0, which the web's JSON encoder writes as `-0.0`.
  factory Hex.fromJson(List<dynamic> json) => Hex((json[0] as num).toInt(), (json[1] as num).toInt());

  final int q;
  final int r;

  int get s => -q - r;

  static const Hex origin = Hex(0, 0);

  /// The six neighbour directions, in rotational order.
  static const List<Hex> directions = [
    Hex(1, 0),
    Hex(1, -1),
    Hex(0, -1),
    Hex(-1, 0),
    Hex(-1, 1),
    Hex(0, 1),
  ];

  Hex operator +(Hex o) => Hex(q + o.q, r + o.r);
  Hex operator -(Hex o) => Hex(q - o.q, r - o.r);
  Hex scale(int k) => Hex(q * k, r * k);

  Hex neighbor(int direction) => this + directions[direction % 6];

  List<Hex> get neighbors => [for (final d in directions) this + d];

  int distanceTo(Hex o) => ((q - o.q).abs() + (r - o.r).abs() + (s - o.s).abs()) ~/ 2;

  bool isAdjacentTo(Hex o) => distanceTo(o) == 1;

  /// All hexes within [radius] of this one (including itself).
  List<Hex> within(int radius) {
    final out = <Hex>[];
    for (var dq = -radius; dq <= radius; dq++) {
      for (var dr = -radius; dr <= radius; dr++) {
        final ds = -dq - dr;
        if (ds.abs() <= radius) out.add(Hex(q + dq, r + dr));
      }
    }
    return out;
  }

  /// `x == 0 ? 0 : x` turns a web build's -0 into a plain 0 (see [Hex.fromJson]).
  List<int> toJson() => [q == 0 ? 0 : q, r == 0 ? 0 : r];

  @override
  int compareTo(Hex other) => q != other.q ? q.compareTo(other.q) : r.compareTo(other.r);

  @override
  bool operator ==(Object other) => other is Hex && other.q == q && other.r == r;

  @override
  int get hashCode => Object.hash(q, r);

  @override
  String toString() => '($q,$r)';
}
