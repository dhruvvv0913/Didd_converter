/// Deterministic pseudo-random numbers (a mulberry32 variant).
///
/// Only 32-bit arithmetic is used, so the exact same sequence is produced on
/// the Dart VM, on phones, and when compiled to JavaScript for the web. This
/// is what makes replays and server/client agreement possible.
class Rng {
  /// Creates a generator. Passing a previous [state] resumes that sequence.
  Rng(int seed) : _state = seed & _mask;

  static const int _mask = 0xFFFFFFFF;
  int _state;

  /// The internal state. Store it to resume the sequence later.
  int get state => _state;

  int nextUint32() {
    _state = (_state + 0x6D2B79F5) & _mask;
    final a = _state;
    var t = _imul(a ^ (a >>> 15), 1 | a);
    t = ((t + _imul(t ^ (t >>> 7), 61 | t)) & _mask) ^ t;
    return (t ^ (t >>> 14)) & _mask;
  }

  /// An integer in `[0, max)`.
  int nextInt(int max) {
    if (max <= 0) throw ArgumentError.value(max, 'max', 'must be positive');
    return nextUint32() % max;
  }

  bool nextBool() => (nextUint32() & 1) == 1;

  /// True with probability `percent / 100`.
  bool chance(int percent) => nextInt(100) < percent;

  T pick<T>(List<T> items) => items[nextInt(items.length)];

  /// Fisher-Yates shuffle, in place.
  void shuffle<T>(List<T> items) {
    for (var i = items.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final tmp = items[i];
      items[i] = items[j];
      items[j] = tmp;
    }
  }

  /// 32-bit multiply that stays exact on the web (no 64-bit products).
  static int _imul(int a, int b) {
    final x = a & _mask;
    final y = b & _mask;
    final xh = (x >>> 16) & 0xFFFF;
    final xl = x & 0xFFFF;
    final yh = (y >>> 16) & 0xFFFF;
    final yl = y & 0xFFFF;
    return (xl * yl + ((((xh * yl) + (xl * yh)) & 0xFFFF) << 16)) & _mask;
  }
}
