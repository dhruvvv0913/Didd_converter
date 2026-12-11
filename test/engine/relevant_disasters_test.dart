import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('new 3-player matches use only relevant disasters; 4 and 5 players and old saves use all seven', () {
    expect(config(players: 3).relevantDisasters, isTrue);
    expect(config(players: 4).relevantDisasters, isFalse);
    expect(config(players: 5).relevantDisasters, isFalse);
    // A match saved before the setting existed replays exactly as it was played.
    expect(
      GameConfig.fromJson({
        'seed': 1,
        'players': ['A', 'B', 'C'],
      }).relevantDisasters,
      isFalse,
    );
    expect(GameConfig.fromJson(config(players: 3).toJson()).relevantDisasters, isTrue);
    expect(GameConfig.fromJson(config(players: 4).toJson()).relevantDisasters, isFalse);
  });

  test('the deck holds only disasters a faction in play profits from or fears', () {
    for (var seed = 1; seed <= 80; seed++) {
      final s = pastSetup(seed: seed, players: 3);
      final relevant = {for (final p in s.players) ...p.faction!.thrives, for (final p in s.players) p.faction!.fears};
      expect(disastersInPlay(s), relevant);
      expect(relevant.length, inInclusiveRange(4, 6), reason: 'any three factions touch 4-6 disasters');
      final rounds = s.schedule.keys.toList()..sort();
      expect(rounds, [for (var r = 3; r <= s.rounds; r++) r], reason: 'seed $seed: a disaster every round from 3');
      expect(s.schedule.values.where((c) => c.ominous).length, Rules.ominousCards);
      for (final r in rounds) {
        final card = s.schedule[r]!;
        expect(relevant, contains(card.type), reason: 'seed $seed round $r');
        final before = s.schedule[r - 1];
        if (before != null && before.severity == card.severity) {
          expect(card.type, isNot(before.type), reason: 'seed $seed: the same disaster twice in a row in round $r');
        }
      }
    }
  });

  test('defenses against disasters that cannot strike are refused; the Sea Wall always counts', () {
    final s = atAct(
      sandbox(
        players: 3,
        factions: [Faction.deepminers, Faction.mariners, Faction.stormcallers],
        res: ResourceBag.of(timber: 5, stone: 5, grain: 5, fish: 5, coal: 5),
      ),
    );
    expect(disastersInPlay(s), {
      DisasterType.earthquake,
      DisasterType.flood,
      DisasterType.cyclone,
      DisasterType.wildfire,
    });
    for (final p in [ProjectType.hospital, ProjectType.granary, ProjectType.lavaChannels]) {
      expect(projectInPlay(s, p), isFalse);
      final bag = Rules.projectCost(p, 0);
      expect(Engine.validate(s, SubmitAct(0, [Contribute(p, bag)])), contains('not needed'), reason: p.label);
    }
    for (final p in [
      ProjectType.seaWall,
      ProjectType.deepFoundations,
      ProjectType.stormShelters,
      ProjectType.firebreaks,
    ]) {
      expect(Engine.validate(s, SubmitAct(0, [Contribute(p, Rules.projectCost(p, 0))])), isNull, reason: p.label);
    }

    // With four players every defense is open, whatever the factions.
    final four = atAct(sandbox(players: 4, res: ResourceBag.of(grain: 5, fish: 5)));
    expect(
      Engine.validate(
        four,
        SubmitAct(0, [Contribute(ProjectType.hospital, Rules.projectCost(ProjectType.hospital, 0))]),
      ),
      isNull,
    );
  });
}
