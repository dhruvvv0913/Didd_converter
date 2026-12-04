import '../content/enums.dart';

/// A mutable count of each [Resource]. Copy before sharing.
class ResourceBag {
  ResourceBag() : _v = List<int>.filled(Resource.values.length, 0);

  ResourceBag._(this._v);

  factory ResourceBag.of({
    int timber = 0,
    int stone = 0,
    int grain = 0,
    int fish = 0,
    int coal = 0,
    int obsidian = 0,
  }) =>
      ResourceBag._([timber, stone, grain, fish, coal, obsidian]);

  factory ResourceBag.single(Resource r, [int n = 1]) => ResourceBag()..[r] = n;

  factory ResourceBag.fromJson(Map<String, dynamic> json) {
    final b = ResourceBag();
    json.forEach((k, v) => b[Resource.values.byName(k)] = (v as num).toInt());
    return b;
  }

  final List<int> _v;

  int operator [](Resource r) => _v[r.index];
  void operator []=(Resource r, int n) => _v[r.index] = n;

  int get total => _v.fold(0, (a, b) => a + b);
  int get basicTotal => total - this[Resource.obsidian];
  int get food => this[Resource.grain] + this[Resource.fish];

  bool get isEmpty => _v.every((x) => x == 0);
  bool get isNotEmpty => !isEmpty;
  bool get hasNegative => _v.any((x) => x < 0);

  /// True if this bag has at least as much of every resource as [cost].
  bool covers(ResourceBag cost) {
    for (var i = 0; i < _v.length; i++) {
      if (_v[i] < cost._v[i]) return false;
    }
    return true;
  }

  void add(ResourceBag o) {
    for (var i = 0; i < _v.length; i++) {
      _v[i] += o._v[i];
    }
  }

  void subtract(ResourceBag o) {
    for (var i = 0; i < _v.length; i++) {
      _v[i] -= o._v[i];
    }
  }

  ResourceBag operator +(ResourceBag o) => copy()..add(o);
  ResourceBag operator -(ResourceBag o) => copy()..subtract(o);

  ResourceBag scaled(int k) => ResourceBag._([for (final x in _v) x * k]);

  /// Element-wise minimum.
  ResourceBag minWith(ResourceBag o) =>
      ResourceBag._([for (var i = 0; i < _v.length; i++) _v[i] < o._v[i] ? _v[i] : o._v[i]]);

  /// What this bag still lacks to cover [cost] (never negative).
  ResourceBag lacking(ResourceBag cost) =>
      ResourceBag._([for (var i = 0; i < _v.length; i++) cost._v[i] > _v[i] ? cost._v[i] - _v[i] : 0]);

  ResourceBag copy() => ResourceBag._(List.of(_v));

  /// Resources with a non-zero count.
  Iterable<Resource> get present => Resource.values.where((r) => this[r] != 0);

  /// The basic resource held in the largest amount (first in list order on ties).
  Resource? mostPlentifulBasic() {
    Resource? best;
    for (final r in Resource.basics) {
      if (this[r] > 0 && (best == null || this[r] > this[best])) best = r;
    }
    return best;
  }

  /// The basic resource held in the smallest amount (first in list order on ties).
  Resource fewestBasic() {
    var best = Resource.basics.first;
    for (final r in Resource.basics) {
      if (this[r] < this[best]) best = r;
    }
    return best;
  }

  Map<String, int> toJson() => {
        for (final r in Resource.values)
          if (this[r] != 0) r.name: this[r],
      };

  @override
  bool operator ==(Object other) {
    if (other is! ResourceBag) return false;
    for (var i = 0; i < _v.length; i++) {
      if (_v[i] != other._v[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_v);

  @override
  String toString() {
    if (isEmpty) return 'nothing';
    return [for (final r in present) '${this[r]} ${r.label}'].join(', ');
  }
}
