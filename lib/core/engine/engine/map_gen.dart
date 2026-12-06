import '../content/enums.dart';
import '../content/rules.dart';
import '../core/hex.dart';
import '../core/rng.dart';
import '../model/game_state.dart';

/// Generates a fair island for [players] (GDD section 3.4), consuming [rng].
Map<Hex, Tile> generateIsland(int players, Rng rng) {
  for (var attempt = 0; attempt < 500; attempt++) {
    final tiles = _tryGenerate(players, rng);
    if (tiles != null && isIslandFair(tiles)) return tiles;
  }
  throw StateError('Could not generate a fair island for $players players.');
}

/// Every non-Volcano land tile sees at least 3 basic resource types within 2 tiles.
bool isIslandFair(Map<Hex, Tile> tiles) {
  for (final t in tiles.values) {
    if (!t.isLand || t.terrain == Terrain.volcano) continue;
    final kinds = <Resource>{};
    for (final h in t.hex.within(2)) {
      final o = tiles[h];
      final r = o?.terrain.produces;
      if (o != null && o.isLand && r != null && r.isBasic) kinds.add(r);
    }
    if (kinds.length < 3) return false;
  }
  return true;
}

Map<Hex, Tile>? _tryGenerate(int players, Rng rng) {
  final mix = Rules.islandMix(players);
  final total = mix.values.fold(0, (a, b) => a + b);

  // 1. Grow an organic, compact shape from the centre.
  final shape = <Hex>[Hex.origin];
  final inShape = <Hex>{Hex.origin};
  while (shape.length < total) {
    final candidates = <Hex>[];
    final seen = <Hex>{};
    for (final h in shape) {
      for (final n in h.neighbors) {
        if (!inShape.contains(n) && seen.add(n)) candidates.add(n);
      }
    }
    final weights = [
      for (final c in candidates)
        () {
          final k = c.neighbors.where(inShape.contains).length;
          return k * k;
        }(),
    ];
    var roll = rng.nextInt(weights.fold(0, (a, b) => a + b));
    var chosen = candidates.last;
    for (var i = 0; i < candidates.length; i++) {
      roll -= weights[i];
      if (roll < 0) {
        chosen = candidates[i];
        break;
      }
    }
    shape.add(chosen);
    inShape.add(chosen);
  }

  bool coastal(Hex h) => h.neighbors.any((n) => !inShape.contains(n));

  // 2. Volcano within 1 tile of the centre, preferably surrounded by land.
  final centre = [
    for (final h in [Hex.origin, ...Hex.origin.neighbors])
      if (inShape.contains(h)) h,
  ];
  final interior = centre.where((h) => !coastal(h)).toList();
  final volcano = rng.pick(interior.isNotEmpty ? interior : centre);
  final terrain = <Hex, Terrain>{volcano: Terrain.volcano};

  // 3. Beaches only on the coast.
  final coast = [
    for (final h in shape)
      if (h != volcano && coastal(h)) h,
  ];
  final beaches = mix[Terrain.beach]!;
  if (coast.length < beaches) return null;
  rng.shuffle(coast);
  for (final h in coast.take(beaches)) {
    terrain[h] = Terrain.beach;
  }

  // 4. At least two Mountains within 2 tiles of the Volcano.
  final nearVolcano = [
    for (final h in shape)
      if (!terrain.containsKey(h) && h.distanceTo(volcano) <= 2) h,
  ];
  if (nearVolcano.length < 2) return null;
  rng.shuffle(nearVolcano);
  for (final h in nearVolcano.take(2)) {
    terrain[h] = Terrain.mountains;
  }

  // 5. Everything else at random.
  final bag = <Terrain>[];
  for (final e in mix.entries) {
    if (e.key == Terrain.volcano || e.key == Terrain.beach) continue;
    final n = e.key == Terrain.mountains ? e.value - 2 : e.value;
    for (var i = 0; i < n; i++) {
      bag.add(e.key);
    }
  }
  final rest = [
    for (final h in shape)
      if (!terrain.containsKey(h)) h,
  ];
  if (rest.length != bag.length) return null;
  rng.shuffle(bag);
  for (var i = 0; i < rest.length; i++) {
    terrain[rest[i]] = bag[i];
  }

  return {for (final h in shape) h: Tile(h, terrain[h]!)};
}
