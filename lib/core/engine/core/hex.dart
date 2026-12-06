/// A hex tile position in axial coordinates (pointy or flat drawing is up to the UI).
class Hex implements Comparable<Hex> {
  const Hex(this.q, this.r);

  factory Hex.fromJson(List<dynamic> json) => Hex(json[0] as int, json[1] as int);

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

  List<int> toJson() => [q, r];

  @override
  int compareTo(Hex other) => q != other.q ? q.compareTo(other.q) : r.compareTo(other.r);

  @override
  bool operator ==(Object other) => other is Hex && other.q == q && other.r == r;

  @override
  int get hashCode => Object.hash(q, r);

  @override
  String toString() => '($q,$r)';
}
