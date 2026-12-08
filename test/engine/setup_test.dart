import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('needs 3 to 5 players', () {
    expect(() => newGame(players: 2), throwsArgumentError);
    expect(() => newGame(players: 6), throwsArgumentError);
    for (final n in [3, 4, 5]) {
      expect(newGame(players: n).playerCount, n);
    }
  });

  test('apply never mutates the state it is given', () {
    final s = newGame();
    final before = s.toJson().toString();
    Engine.apply(s, PickFaction(s.draftOrder.first, Faction.healers));
    expect(s.toJson().toString(), before);
  });

  test('faction draft follows the draft order and factions are unique', () {
    var s = newGame();
    final first = s.draftOrder[0];
    final second = s.draftOrder[1];
    expect(Engine.validate(s, PickFaction(second, Faction.ashborn)), isNotNull);
    s = Engine.apply(s, PickFaction(first, Faction.ashborn));
    expect(Engine.validate(s, PickFaction(second, Faction.ashborn)), contains('taken'));
    expect(() => Engine.apply(s, PickFaction(second, Faction.ashborn)), throwsA(isA<IllegalActionException>()));
  });

  test('objectives: two different ones dealt to each player, keep one of yours', () {
    var s = newGame();
    for (final p in s.draftOrder) {
      final free = Faction.values.firstWhere((f) => s.players.every((x) => x.faction != f));
      s = Engine.apply(s, PickFaction(p, free));
    }
    expect(s.phase, Phase.objectives);
    final all = [for (final p in s.players) ...p.dealtObjectives];
    expect(all.length, 8);
    expect(all.toSet().length, 8);
    final notMine = s.players[1].dealtObjectives.first;
    expect(Engine.validate(s, KeepObjective(0, notMine)), isNotNull);
    for (final p in s.players) {
      s = Engine.apply(s, KeepObjective(p.id, p.dealtObjectives.last));
    }
    expect(s.phase, Phase.placement);
    expect(s.players.where((p) => p.loyalty == Loyalty.salvager).length, lessThanOrEqualTo(1));
  });

  test('placement: settlements spaced apart, outposts next to your own land', () {
    var s = newGame();
    while (s.phase != Phase.placement) {
      s = Engine.apply(s, const EndPhase());
    }
    final firstStep = s.placementOrder.first;
    final site = startSites(s, firstStep.player, settlement: true).first;
    s = Engine.apply(s, PlaceStart(firstStep.player, site));
    final next = s.placementOrder[1].player;
    final tooClose = site.neighbors.firstWhere((h) => s.tiles[h] != null && isBuildableEmpty(s.tiles[h]!));
    expect(Engine.validate(s, PlaceStart(next, tooClose)), isNotNull);
    while (s.phase == Phase.placement) {
      s = Engine.apply(s, const EndPhase());
    }
    for (final p in s.players) {
      final owned = ownedTiles(s, p.id).toList();
      expect(owned.map((t) => t.level).toList()..sort(), [1, 2]);
    }
  });

  test('after setup: round 1 forecast, starting resources and Healer cure', () {
    final s = pastSetup();
    expect(s.phase, Phase.forecast);
    expect(s.round, 1);
    for (final p in s.players) {
      expect(p.res, Rules.startingResources()..add(Rules.factionBonus(p.faction!)));
      expect(p.cures.length, p.faction == Faction.healers ? 1 : 0);
    }
  });

  test('disaster schedule: severities by era, two hidden ominous cards, no repeats in a pile', () {
    for (var seed = 1; seed <= 50; seed++) {
      final s = newGame(seed: seed);
      expect(s.schedule.containsKey(1), isFalse);
      expect(s.schedule.containsKey(2), isFalse);
      expect(s.schedule[3]!.severity, 1);
      for (var r = 4; r <= 8; r++) {
        expect(s.schedule[r]!.severity, 2);
      }
      for (var r = 9; r <= 12; r++) {
        expect(s.schedule[r]!.severity, 3);
      }
      expect(s.schedule.values.where((c) => c.ominous).length, Rules.ominousCards);
      final unrest = [for (var r = 4; r <= 8; r++) s.schedule[r]!.type];
      expect(unrest.toSet().length, unrest.length);
    }
  });
}
