import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Factions chosen so nobody thrives on or fears the disaster under test unless intended.
GameState arena(List<Faction> factions, {ResourceBag? res}) =>
    sandbox(factions: factions, res: res ?? ResourceBag.of(timber: 2, stone: 2, grain: 2, fish: 2));

const _neutral = [Faction.healers, Faction.stormcallers, Faction.ashborn, Faction.deepminers];

void main() {
  test('a Flood sinks coastal tiles; buildings there are lost, Mariners become Stilt Villages', () {
    final s = arena([Faction.mariners, Faction.healers, Faction.ashborn, Faction.stormcallers]);
    final coast = coastalLand(s).take(2).map((t) => t.hex).toList();
    build(s, 0, coast[0], level: 2);
    build(s, 1, coast[1], level: 1);
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.flood, 2), targets: coast));
    expect(t.tiles[coast[0]]!.terrain, Terrain.shallows);
    expect(t.tiles[coast[0]]!.stilt, isTrue);
    expect(t.tiles[coast[0]]!.owner, 0);
    expect(t.tiles[coast[1]]!.terrain, Terrain.shallows);
    expect(t.tiles[coast[1]]!.owner, isNull);
    expect(t.players[1].lostBuildingToDisaster, isTrue);
    expect(t.collapse, 2);
    expect(t.players[0].res[Resource.fish], 2 + 2, reason: 'Mariners thrive on floods');
    expect(checkInvariants(t), isEmpty);
  });

  test('a defense project lowers the effective severity', () {
    final s = arena(_neutral);
    final coast = coastalLand(s).take(3).map((t) => t.hex).toList();
    s.projects[ProjectType.seaWall]!
      ..trueLevel = 1
      ..pledgedLevel = 1;
    var t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.flood, 2), targets: coast));
    expect(t.collapse, 1);
    expect(t.tiles[coast[0]]!.terrain, Terrain.shallows);
    expect(t.tiles[coast[1]]!.isLand, isTrue);
    s.projects[ProjectType.seaWall]!
      ..trueLevel = 2
      ..pledgedLevel = 2;
    t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.flood, 2), targets: coast));
    expect(t.collapse, 0);
    expect(events(t, 'strike').last.text, contains('fizzles'));
  });

  test('an Earthquake damages buildings and cracks the coast; Deepminers are immune', () {
    final s = arena([Faction.deepminers, Faction.healers, Faction.ashborn, Faction.stormcallers]);
    final land = [...coastalLand(s).take(1), ...inlandLand(s).take(1)].map((t) => t.hex).toList();
    build(s, 0, land[0], level: 2);
    build(s, 1, land[1], level: 2);
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.earthquake, 2), targets: land));
    expect(t.tiles[land[0]]!.level, 2);
    expect(t.tiles[land[0]]!.cracked, isTrue);
    expect(t.tiles[land[1]]!.level, 1);
  });

  test('a Citadel shrugs off one level of damage', () {
    final s = arena(_neutral);
    final h = inlandLand(s).first.hex;
    build(s, 1, h, level: 3);
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.earthquake, 1), targets: [h]));
    expect(t.tiles[h]!.level, 3);
  });

  test('Volcano lava becomes Obsidian; still-flowing lava strikes next round unless channelled', () {
    final s = arena(_neutral);
    final land = inlandLand(s).take(2).map((t) => t.hex).toList();
    build(s, 1, land[0], level: 2);
    var t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.volcano, 1), targets: land));
    expect(t.tiles[land[0]]!.terrain, Terrain.obsidianField);
    expect(t.tiles[land[0]]!.owner, isNull);
    expect(t.pendingLava, land[1]);
    final channelled = t.copy();
    channelled.projects[ProjectType.lavaChannels]!
      ..trueLevel = 1
      ..pledgedLevel = 1;
    t = resolveRound(atAct(t));
    expect(t.tiles[land[1]]!.terrain, Terrain.obsidianField);
    final c = resolveRound(atAct(channelled));
    expect(c.tiles[land[1]]!.terrain, isNot(Terrain.obsidianField));
  });

  test('Ashborn buildings survive lava and fire', () {
    final s = arena([Faction.ashborn, Faction.healers, Faction.stormcallers, Faction.deepminers]);
    final forest = s.tiles.values.firstWhere((t) => t.terrain == Terrain.forest).hex;
    build(s, 0, forest, level: 2);
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.wildfire, 1), targets: [forest]));
    expect(t.tiles[forest]!.terrain, Terrain.ashland);
    expect(t.tiles[forest]!.level, 2);
  });

  test('Wildfire burns forests to Ashland and damages buildings', () {
    final s = arena(_neutral);
    final forest = s.tiles.values.firstWhere((t) => t.terrain == Terrain.forest).hex;
    build(s, 0, forest, level: 2);
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.wildfire, 1), targets: [forest]));
    expect(t.tiles[forest]!.terrain, Terrain.ashland);
    expect(t.tiles[forest]!.level, 1);
    expect(t.tiles[forest]!.smolderRound, t.round);
  });

  test('a Cyclone hits two tiles per point of severity along its path', () {
    final s = arena(_neutral);
    final path = inlandLand(s).take(3).map((t) => t.hex).toList();
    for (final h in path) {
      build(s, 0, h, level: 2);
    }
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.cyclone, 1), targets: path));
    expect([for (final h in path) t.tiles[h]!.level], [1, 1, 2]);
  });

  test('Plague infects the busiest traders; Healers are immune', () {
    final s = arena(_neutral);
    s.players[0].tradesByRound[s.round] = 5;
    s.players[1].tradesByRound[s.round] = 4;
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.plague, 1)));
    expect(t.players[0].infected, isFalse, reason: 'player 0 leads the Healers');
    expect(t.players[1].infected, isTrue);
    expect(t.players.where((p) => p.infected).length, 1);
    expect(t.players[0].cures.length, 1, reason: 'Healers thrive on plague');
  });

  test('Drought halves food production for E rounds', () {
    final s = arena(_neutral);
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.drought, 2)));
    expect(t.droughtRemaining, 2);
  });

  test('chain reaction: a Flood right after an Earthquake is one worse', () {
    final s = arena(_neutral);
    s.previousStrike = DisasterType.earthquake;
    final coast = coastalLand(s).take(4).map((t) => t.hex).toList();
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.flood, 1), targets: coast));
    expect(t.collapse, 2);
  });

  test('a feared disaster costs that faction E resources', () {
    final s = arena([Faction.deepminers, Faction.healers, Faction.ashborn, Faction.stormcallers]);
    final coast = coastalLand(s).take(2).map((t) => t.hex).toList();
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.flood, 2), targets: coast));
    expect(t.players[0].res.total, 8 - 2);
    expect(t.players[1].res.total, 8);
  });

  test('the unexposed Salvager scavenges ruins', () {
    final s = arena(_neutral);
    s.players[3].loyalty = Loyalty.salvager;
    final land = inlandLand(s).take(2).map((t) => t.hex).toList();
    build(s, 0, land[0]);
    build(s, 1, land[1]);
    final t = resolveRound(atAct(s, card: const DisasterCard(DisasterType.earthquake, 2), targets: land));
    expect(t.tiles[land[0]]!.owner, isNull);
    expect(t.players[3].res.total, 8 + 2);
  });
}
