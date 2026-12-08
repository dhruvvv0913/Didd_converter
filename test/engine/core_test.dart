import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

void main() {
  group('Rng', () {
    test('same seed gives the same sequence', () {
      final a = Rng(42);
      final b = Rng(42);
      for (var i = 0; i < 1000; i++) {
        expect(a.nextUint32(), b.nextUint32());
      }
    });

    test('different seeds differ', () {
      final a = [for (var i = 0, r = Rng(1); i < 10; i++) r.nextUint32()];
      final b = [for (var i = 0, r = Rng(2); i < 10; i++) r.nextUint32()];
      expect(a, isNot(b));
    });

    test('resuming from state continues the sequence', () {
      final a = Rng(7);
      for (var i = 0; i < 5; i++) {
        a.nextUint32();
      }
      final b = Rng(a.state);
      expect(b.nextUint32(), a.nextUint32());
    });

    test('golden values match the reference mulberry32 (web and VM must agree)', () {
      final r = Rng(1);
      expect([r.nextUint32(), r.nextUint32(), r.nextUint32()], _goldenSeed1);
    });

    test('values stay 32-bit and nextInt stays in range', () {
      final r = Rng(99);
      for (var i = 0; i < 10000; i++) {
        final v = r.nextUint32();
        expect(v, inInclusiveRange(0, 0xFFFFFFFF));
        expect(r.nextInt(7), inInclusiveRange(0, 6));
      }
    });

    test('shuffle is a permutation', () {
      final xs = List.generate(50, (i) => i);
      Rng(3).shuffle(xs);
      expect(xs.toSet().length, 50);
      expect(xs, isNot(List.generate(50, (i) => i)));
    });
  });

  group('Hex', () {
    test('distance and neighbours', () {
      const h = Hex(2, -1);
      expect(h.neighbors.toSet().length, 6);
      for (final n in h.neighbors) {
        expect(h.distanceTo(n), 1);
        expect(n.distanceTo(h), 1);
      }
      expect(Hex.origin.distanceTo(const Hex(3, -3)), 3);
    });

    test('within(r) has 1 + 3r(r+1) hexes', () {
      for (var r = 0; r <= 4; r++) {
        expect(Hex.origin.within(r).length, 1 + 3 * r * (r + 1));
      }
    });

    test('json round trip and ordering', () {
      const h = Hex(-3, 5);
      expect(Hex.fromJson(h.toJson()), h);
      final list = [const Hex(1, 0), const Hex(0, 1), const Hex(0, 0)]..sort();
      expect(list.first, const Hex(0, 0));
    });
  });

  group('ResourceBag', () {
    test('covers, lacking and minWith', () {
      final have = ResourceBag.of(timber: 2, stone: 1);
      final cost = ResourceBag.of(timber: 1, stone: 2, coal: 1);
      expect(have.covers(cost), isFalse);
      expect(have.lacking(cost), ResourceBag.of(stone: 1, coal: 1));
      expect(have.minWith(cost), ResourceBag.of(timber: 1, stone: 1));
      expect(have.covers(ResourceBag.of(timber: 2)), isTrue);
    });

    test('most plentiful and fewest', () {
      final b = ResourceBag.of(timber: 1, grain: 3, fish: 3, obsidian: 9);
      expect(b.mostPlentifulBasic(), Resource.grain);
      expect(b.fewestBasic(), Resource.stone);
      expect(ResourceBag().mostPlentifulBasic(), isNull);
    });

    test('json and honor value', () {
      final b = ResourceBag.of(stone: 2, obsidian: 1);
      expect(ResourceBag.fromJson(b.toJson()), b);
      expect(Rules.honorValue(b), 4);
      expect(b.basicTotal, 2);
    });
  });
}

/// First three outputs for seed 1, verified against the reference JavaScript mulberry32
/// (Math.imul) running in Node. The same numbers must come out when this package is
/// compiled to JavaScript for the web (run: dart test -p chrome test/core_test.dart).
const _goldenSeed1 = [2693262067, 11749833, 2265367787];
