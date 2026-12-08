import 'dart:math' as math;

import '../content/enums.dart';
import '../content/rules.dart';
import '../core/hex.dart';
import '../core/resources.dart';
import '../model/game_state.dart';

// Read-only helpers shared by the engine, bots and the app.

bool isCoastal(GameState s, Hex h) {
  final t = s.tiles[h];
  if (t == null || !t.isLand) return false;
  return h.neighbors.any((n) {
    final o = s.tiles[n];
    return o == null || !o.isLand;
  });
}

Iterable<Tile> ownedTiles(GameState s, int player) => s.tiles.values.where((t) => t.owner == player);

int buildingCount(GameState s, int player) => ownedTiles(s, player).length;

bool adjacentToOwned(GameState s, int player, Hex h) => h.neighbors.any((n) => s.tiles[n]?.owner == player);

/// Empty land where an Outpost could stand.
bool isBuildableEmpty(Tile t) => t.isLand && t.terrain != Terrain.volcano && t.level == 0 && t.owner == null;

Hex? volcanoHex(GameState s) {
  for (final t in s.tiles.values) {
    if (t.terrain == Terrain.volcano) return t.hex;
  }
  return null;
}

/// Legal tiles for a starting Settlement or Outpost.
List<Hex> startSites(GameState s, int player, {required bool settlement}) {
  final empty = [
    for (final t in s.tiles.values)
      if (isBuildableEmpty(t)) t.hex,
  ];
  if (settlement) {
    final others = [
      for (final t in s.tiles.values)
        if (t.owner != null && t.owner != player) t.hex,
    ];
    final spaced = empty.where((h) => others.every((o) => o.distanceTo(h) >= Rules.startMinDistance)).toList();
    return spaced.isNotEmpty ? spaced : empty;
  }
  final adjacent = empty.where((h) => adjacentToOwned(s, player, h)).toList();
  return adjacent.isNotEmpty ? adjacent : empty;
}

/// Whether [player] may claim [h] with an ordinary BuildOutpost order (ignoring cost).
bool canClaimOutpost(GameState s, int player, Hex h) {
  final t = s.tiles[h];
  if (t == null || !isBuildableEmpty(t)) return false;
  if (adjacentToOwned(s, player, h)) return true;
  if (s.players[player].faction != Faction.mariners || !isCoastal(s, h)) return false;
  return ownedTiles(s, player).any((o) => o.hex.distanceTo(h) <= Rules.marinersCoastalReach);
}

/// Legal targets for an ordinary BuildOutpost order.
List<Hex> outpostSites(GameState s, int player) => [
      for (final t in s.tiles.values)
        if (canClaimOutpost(s, player, t.hex)) t.hex,
    ];

/// How many of [give] [player] pays the Market for one resource.
int marketRateFor(GameState s, int player, Resource give) =>
    give == Resource.coal && s.players[player].faction == Faction.deepminers
        ? Rules.deepminersCoalRate
        : Rules.marketRate;

ResourceBag outpostCostFor(GameState s, int player, Hex h) {
  final t = s.tiles[h];
  if (s.players[player].faction == Faction.ashborn &&
      t != null &&
      (t.ruined || t.terrain == Terrain.ashland || t.terrain == Terrain.obsidianField)) {
    return Rules.ashbornCheapOutpostCost();
  }
  return Rules.outpostCost();
}

bool abilityAvailable(GameState s, int player) => s.players[player].abilityEra != s.era;

/// Disasters that can strike this island. With [GameConfig.relevantDisasters], once the draft
/// is over, only those some faction in play profits from or fears; otherwise all seven.
Set<DisasterType> disastersInPlay(GameState s) {
  if (!s.config.relevantDisasters || s.players.any((p) => p.faction == null)) return DisasterType.values.toSet();
  return {
    for (final p in s.players) ...p.faction!.thrives,
    for (final p in s.players) p.faction!.fears,
  };
}

/// Whether the island needs [type]. The Sea Wall always counts: level 2 stops the Tide Rise.
bool projectInPlay(GameState s, ProjectType type) =>
    type == ProjectType.seaWall || disastersInPlay(s).contains(type.protects);

/// Chain reaction: extra Severity when [type] strikes right after a related disaster.
int chainBonus(GameState s, DisasterType type) {
  final prev = s.previousStrike;
  if (type == DisasterType.flood && prev == DisasterType.earthquake) return 1;
  if (type == DisasterType.volcano && prev == DisasterType.earthquake) return 1;
  if (type == DisasterType.plague && prev == DisasterType.flood) return 1;
  return 0;
}

/// Food [player] must pay at the next end-of-era Feeding.
int foodUpkeepFor(GameState s, int player) =>
    ownedTiles(s, player).fold(0, (sum, t) => sum + Rules.foodUpkeep[t.level]);

/// Hexes along a cyclone path, in travel order (land tiles and Stilt Villages only).
List<Hex> cyclonePath(GameState s, int direction, int lane) {
  final d = Hex.directions[direction % 6];
  final perp = Hex.directions[(direction + 1) % 6];
  final base = perp.scale(lane);
  final out = <Hex>[];
  for (var t = -12; t <= 12; t++) {
    final h = base + d.scale(t);
    final tile = s.tiles[h];
    if (tile != null && (tile.isLand || tile.hasBuilding)) out.add(h);
  }
  return out;
}

/// Tiles whose owners can't trade this round because of the forecast Cyclone.
Set<Hex> cycloneDangerZone(GameState s) {
  final cur = s.current;
  if (cur == null || cur.card.type != DisasterType.cyclone) return const {};
  return cur.targets.take(2 * cur.card.severity).toSet();
}

bool isTradeBlocked(GameState s, int player) {
  if (s.quarantined == player) return true;
  for (final h in cycloneDangerZone(s)) {
    if (s.tiles[h]?.owner == player) return true;
  }
  return false;
}

/// The next disaster cards the Observatory reveals (round -> card).
Map<int, DisasterCard> upcomingCards(GameState s) => {
      for (var r = s.round + 1; r <= s.round + Rules.observatoryForecastRounds; r++)
        if (s.schedule[r] != null) r: s.schedule[r]!,
    };

/// What [player] will produce this round if nothing changes.
ResourceBag productionFor(GameState s, int player) {
  final p = s.players[player];
  final out = ResourceBag();
  for (final t in s.tiles.values) {
    if (t.owner != player || t.level == 0) continue;
    if (t.smolderRound == s.round) continue;
    final r = t.terrain.produces;
    if (r == null) continue;
    if (t.terrain == Terrain.shallows && !t.stilt) continue;
    var n = t.terrain == Terrain.obsidianField ? Rules.obsidianProduction[t.level] : Rules.production[t.level];
    if (p.faction == Faction.deepminers && t.terrain == Terrain.mountains) {
      out[Resource.stone] += Rules.deepminersMountainStone;
    }
    if (p.faction == Faction.ashborn && t.terrain == Terrain.obsidianField) n += 1;
    if (t.terrain == Terrain.fields && t.siltRound == s.round) n *= 2;
    out[r] += n;
  }
  if (p.faction == Faction.mariners) {
    var grounds = 0;
    for (final t in s.tiles.values) {
      if (t.terrain == Terrain.shallows && t.level == 0 && adjacentToOwned(s, player, t.hex)) grounds++;
    }
    out[Resource.fish] += math.min(grounds, Rules.maxFishingGrounds);
  }
  if (s.droughtRemaining > 0) {
    out[Resource.grain] = out[Resource.grain] ~/ 2;
    out[Resource.fish] = out[Resource.fish] ~/ 2;
  }
  if (p.infected) {
    for (var i = 0; i < Rules.infectionPenalty; i++) {
      final r = out.mostPlentifulBasic() ?? (out[Resource.obsidian] > 0 ? Resource.obsidian : null);
      if (r == null) break;
      out[r]--;
    }
  }
  return out;
}

// ---- Scoring ------------------------------------------------------------------

int buildingLegacy(GameState s, int player) =>
    ownedTiles(s, player).fold(0, (sum, t) => sum + Rules.legacy[t.level]);

/// Legacy without end-of-game bonuses (used for tile races and live scoreboards).
int currentLegacy(GameState s, int player) =>
    buildingLegacy(s, player) +
    (s.observatoryOwner == player ? Rules.observatoryLegacy : 0) +
    s.players[player].honor ~/ Rules.honorPerLegacy;

bool factionGoalMet(GameState s, int player) {
  final p = s.players[player];
  final owned = ownedTiles(s, player).toList();
  return switch (p.faction) {
    Faction.deepminers =>
      owned.where((t) => t.terrain == Terrain.mountains || t.terrain == Terrain.hills).length >=
          Rules.deepminersGoalTiles,
    Faction.healers => p.brewedCuresUsed >= Rules.healersGoalCures,
    Faction.mariners => owned.where((t) => t.stilt || isCoastal(s, t.hex)).length >= Rules.marinersGoalTiles,
    Faction.stormcallers => p.cycloneDamageToOthers >= Rules.stormcallersGoalHits,
    Faction.ashborn =>
      owned.where((t) => t.terrain == Terrain.ashland || t.terrain == Terrain.obsidianField).length >=
          Rules.ashbornGoalTiles,
    null => false,
  };
}

bool objectiveMet(GameState s, int player) {
  final p = s.players[player];
  final owned = ownedTiles(s, player).toList();
  final volcano = volcanoHex(s);
  return switch (p.objective) {
    Objective.coastalBaron => owned.where((t) => isCoastal(s, t.hex)).length >= 4,
    Objective.highlander => volcano != null && owned.where((t) => t.hex.isAdjacentTo(volcano)).length >= 3,
    Objective.merchantPrince => p.tradesCompleted >= 8,
    Objective.hoarder => p.res.basicTotal >= 10,
    Objective.masterBuilder => owned.where((t) => t.level >= 2).length >= 3,
    Objective.patron => p.topContributorCount >= 2,
    Objective.untouched => !p.lostBuildingToDisaster,
    Objective.rebuilder => p.rebuiltCount >= 3,
    Objective.diversified => Resource.basics.every((r) => owned.any((t) => t.terrain.produces == r)),
    Objective.stargazer => s.observatoryOwner == player,
    Objective.cleanBill => !p.everInfected,
    Objective.opportunist => p.thriveCount >= 3,
    null => false,
  };
}

ScoreBreakdown scoreFor(GameState s, int player) => ScoreBreakdown(
      buildings: buildingLegacy(s, player),
      observatory: s.observatoryOwner == player ? Rules.observatoryLegacy : 0,
      honorLegacy: s.players[player].honor ~/ Rules.honorPerLegacy,
      factionGoal: factionGoalMet(s, player) ? Rules.factionGoalLegacy : 0,
      objective: objectiveMet(s, player) ? Rules.objectiveLegacy : 0,
    );

Map<int, ScoreBreakdown> computeScores(GameState s) => {for (final p in s.players) p.id: scoreFor(s, p.id)};

/// One public fact about a player that bears on whether they are the Salvager.
class Evidence {
  const Evidence(this.text, this.weight);

  final String text;

  /// Above 0 points toward the Salvager, below 0 away from it.
  final int weight;

  bool get suspicious => weight > 0;
}

/// Honor value each player ever pledged to projects that later crumbled (public: pledges are
/// announced, and a crumble reveals the project was rotten).
Map<int, int> crumbledPledges(GameState s) {
  final out = <int, int>{};
  for (final proj in s.projects.values) {
    if (!proj.crumbled) continue;
    for (final e in proj.pledgedBy.entries) {
      out[e.key] = (out[e.key] ?? 0) + e.value;
    }
  }
  return out;
}

/// Everything the table can see that speaks for or against [player] being the Salvager, most
/// telling first. Uses only public information, so it is the same on every phone.
List<Evidence> publicEvidence(GameState s, int player) {
  final p = s.players[player];
  if (p.exposed) return const [Evidence('Exposed as the Salvager.', 100)];
  if (p.cleared) return const [Evidence('Proven loyal: a vote passed against them and they were not the Salvager.', -100)];
  final out = <Evidence>[];
  for (final proj in s.projects.values) {
    final amount = proj.pledgedBy[player] ?? 0;
    if (proj.crumbled && amount > 0) {
      out.add(Evidence('Pledged $amount to the ${proj.type.label}, which crumbled (rotten materials).', amount * 2));
    }
  }
  int pledged(int id) => s.projects.values.fold(0, (sum, proj) => sum + (proj.pledgedBy[id] ?? 0));
  final others = [for (final o in s.players) if (o.id != player) pledged(o.id)];
  final mine = pledged(player);
  final average = others.isEmpty ? 0.0 : others.reduce((a, b) => a + b) / others.length;
  if (average >= 4) {
    if (mine * 2 < average) {
      out.add(Evidence('Pledged $mine to defenses in all; the others average ${average.round()}.', 1));
    } else if (mine > average * 1.5) {
      out.add(Evidence('Pledged $mine to defenses in all, well above the others\' ${average.round()}.', -1));
    }
  }
  if (p.cycloneDamageToOthers > 0) {
    out.add(Evidence('Steered a Cyclone into ${p.cycloneDamageToOthers} of other players\' buildings.', 1));
  }
  out.sort((a, b) => b.weight.abs().compareTo(a.weight.abs()));
  return out;
}
