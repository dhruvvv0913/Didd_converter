import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

void main() {
  for (final n in [3, 4, 5]) {
    group('$n-player island', () {
      test('has exactly the terrain mix, one volcano, and is fair', () {
        final mix = Rules.islandMix(n);
        for (var seed = 1; seed <= 150; seed++) {
          final tiles = generateIsland(n, Rng(seed));
          final land = tiles.values.where((t) => t.isLand).toList();
          for (final e in mix.entries) {
            expect(land.where((t) => t.terrain == e.key).length, e.value, reason: 'seed $seed ${e.key}');
          }
          expect(land.length, mix.values.reduce((a, b) => a + b));
          expect(isIslandFair(tiles), isTrue, reason: 'seed $seed');
        }
      });

      test('land is one connected piece', () {
        for (var seed = 1; seed <= 150; seed++) {
          final tiles = generateIsland(n, Rng(seed));
          final land = {
            for (final t in tiles.values)
              if (t.isLand) t.hex,
          };
          final seen = <Hex>{land.first};
          final queue = [land.first];
          while (queue.isNotEmpty) {
            for (final nb in queue.removeLast().neighbors) {
              if (land.contains(nb) && seen.add(nb)) queue.add(nb);
            }
          }
          expect(seen.length, land.length, reason: 'seed $seed');
        }
      });

      test('the same seed gives the same island', () {
        final a = generateIsland(n, Rng(77));
        final b = generateIsland(n, Rng(77));
        expect({for (final t in a.values) t.hex: t.terrain}, {for (final t in b.values) t.hex: t.terrain});
      });
    });
  }
}
