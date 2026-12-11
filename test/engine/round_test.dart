import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('production', () {
    test('ending the Forecast pays out production', () {
      final s = pastSetup();
      final expected = [for (final p in s.players) p.res + productionFor(s, p.id)];
      final t = Engine.apply(s, const EndPhase());
      expect(t.phase, Phase.negotiate);
      for (final p in t.players) {
        expect(p.res, expected[p.id]);
      }
    });

    test('drought halves food, infection costs two, smoldering tiles produce nothing', () {
      final s = sandbox(factions: [Faction.healers, Faction.mariners, Faction.ashborn, Faction.stormcallers]);
      final field = s.tiles.values.firstWhere((t) => t.terrain == Terrain.fields);
      final forest = s.tiles.values.firstWhere((t) => t.terrain == Terrain.forest);
      build(s, 0, field.hex, level: 2);
      build(s, 0, forest.hex, level: 2);
      expect(productionFor(s, 0), ResourceBag.of(grain: 2, timber: 2));
      s.droughtRemaining = 1;
      expect(productionFor(s, 0), ResourceBag.of(grain: 1, timber: 2));
      s.droughtRemaining = 0;
      s.players[0].infected = true;
      expect(productionFor(s, 0).total, 2);
      s.players[0].infected = false;
      forest.smolderRound = s.round;
      expect(productionFor(s, 0), ResourceBag.of(grain: 2));
    });

    test('Deepminers dig extra Stone from Mountains', () {
      final s = sandbox(factions: [Faction.deepminers, Faction.mariners, Faction.ashborn, Faction.stormcallers]);
      final mountain = s.tiles.values.firstWhere((t) => t.terrain == Terrain.mountains);
      build(s, 0, mountain.hex);
      expect(productionFor(s, 0), ResourceBag.of(coal: 1, stone: Rules.deepminersMountainStone));
    });
  });

  group('trading', () {
    GameState negotiating() {
      final s = sandbox(res: ResourceBag.of(timber: 3, stone: 3, grain: 3, fish: 3));
      s.phase = Phase.negotiate;
      return s;
    }

    test('an accepted offer moves resources and is announced to everyone', () {
      var s = negotiating();
      s = Engine.apply(s, ProposeTrade(0, to: 1, give: ResourceBag.of(timber: 2), get: ResourceBag.of(stone: 1)));
      final offer = s.offers.single;
      expect(Engine.validate(s, AcceptTrade(2, offer.id)), isNotNull, reason: 'not addressed to player 2');
      s = Engine.apply(s, AcceptTrade(1, offer.id));
      expect(s.players[0].res, ResourceBag.of(timber: 1, stone: 4, grain: 3, fish: 3));
      expect(s.players[1].res, ResourceBag.of(timber: 5, stone: 2, grain: 3, fish: 3));
      expect(s.players[0].tradesCompleted, 1);
      expect(events(s, 'trade').single.visibleTo, isNull);
      expect(s.offers, isEmpty);
    });

    test('you cannot offer or accept what you do not have', () {
      var s = negotiating();
      expect(Engine.validate(s, ProposeTrade(0, to: 1, give: ResourceBag.of(coal: 1), get: ResourceBag())), isNotNull);
      s = Engine.apply(s, ProposeTrade(0, to: 1, give: ResourceBag.of(timber: 1), get: ResourceBag.of(coal: 2)));
      expect(Engine.validate(s, AcceptTrade(1, s.offers.single.id)), isNotNull);
    });

    test('the Market trades 3 for 1; Deepminers sell Coal at their own rate (a setting)', () {
      var s = negotiating();
      s.players[0].faction = Faction.deepminers;
      expect(marketRateFor(s, 0, Resource.coal), Rules.deepminersCoalRate);
      expect(marketRateFor(s, 0, Resource.timber), Rules.marketRate);
      s.players[0].res[Resource.coal] = Rules.deepminersCoalRate;
      s = Engine.apply(s, MarketTrade(0, give: Resource.coal, get: Resource.stone));
      expect(s.players[0].res[Resource.coal], 0);
      expect(s.players[0].res[Resource.stone], 4);
      s = Engine.apply(s, MarketTrade(1, give: Resource.timber, get: Resource.coal));
      expect(s.players[1].res, ResourceBag.of(stone: 3, grain: 3, fish: 3, coal: 1));
    });

    test('trading with an infected player spreads the Plague (Healers are immune)', () {
      var s = negotiating();
      s.players[1].infected = true;
      s = Engine.apply(s, ProposeTrade(0, to: 1, give: ResourceBag.of(timber: 1), get: ResourceBag.of(grain: 1)));
      s = Engine.apply(s, AcceptTrade(1, s.offers.single.id));
      expect(s.players[0].infected, s.players[0].faction != Faction.healers);
    });

    test('gifts to a player hit last round earn Honor, capped per round', () {
      var s = negotiating();
      s.players[1].hitRound = s.round - 1;
      s = Engine.apply(s, ProposeTrade(0, to: 1, give: ResourceBag.of(timber: 3, stone: 3), get: ResourceBag()));
      s = Engine.apply(s, AcceptTrade(1, s.offers.single.id));
      expect(s.players[0].honor, Rules.aidHonorCapPerRound);
    });
  });

  group('upkeep', () {
    test('storage overflow is discarded at the end of the round', () {
      final s = sandbox(res: ResourceBag.of(timber: 10, stone: 10));
      final t = resolveRound(atAct(s));
      for (final p in t.players) {
        expect(p.res.basicTotal, Rules.storageLimit);
      }
    });

    test('a Warehouse raises storage', () {
      final s = sandbox(res: ResourceBag.of(timber: 10, stone: 10));
      final hex = inlandLand(s).first.hex;
      build(s, 0, hex);
      s.players[0].improvements[Improvement.warehouse] = hex;
      final t = resolveRound(atAct(s));
      expect(t.players[0].res.basicTotal, Rules.warehouseStorageLimit);
    });

    test('Feeding at the end of an era downgrades unfed buildings', () {
      final s = sandbox(res: ResourceBag.of(grain: 1));
      final land = inlandLand(s).take(2).toList();
      build(s, 0, land[0].hex, level: 2);
      build(s, 0, land[1].hex, level: 2);
      s.round = 3;
      s.schedule.remove(3);
      final t = resolveRound(atAct(s));
      expect(t.players[0].res.food, 0);
      final levels = [for (final l in land) t.tiles[l.hex]!.level]..sort();
      expect(levels, [1, 2]);
    });

    test('the Great Tide adds 1 Collapse per round from round 9 unless the Sea Wall is complete', () {
      final s = sandbox();
      s.round = 9;
      s.schedule.remove(9);
      expect(resolveRound(atAct(s)).collapse, 1);
      final walled = s.copy();
      walled.projects[ProjectType.seaWall]!
        ..trueLevel = 2
        ..pledgedLevel = 2;
      expect(resolveRound(atAct(walled)).collapse, 0);
    });
  });

  group('projects and restoration', () {
    test('pledging earns Honor; completing a level pays the top contributor', () {
      final s = sandbox(res: ResourceBag.of(timber: 5, stone: 5));
      s.round = 1;
      final t = resolveRound(
        atAct(s),
        orders: {
          0: [Contribute(ProjectType.seaWall, ResourceBag.of(stone: 3))],
          1: [Contribute(ProjectType.seaWall, ResourceBag.of(timber: 1))],
        },
      );
      final wall = t.projects[ProjectType.seaWall]!;
      expect(wall.trueLevel, 1);
      expect(wall.pledgedLevel, 1);
      expect(t.players[0].honor, 3 + Rules.topContributorBonus);
      expect(t.players[1].honor, 1);
      expect(t.players[0].topContributorCount, 1);
    });

    test('pledges never take resources a project does not need, and overflow is refunded', () {
      final s = sandbox(res: ResourceBag.of(stone: 9, timber: 1));
      expect(
        Engine.validate(atAct(s), SubmitAct(0, [Contribute(ProjectType.seaWall, ResourceBag.of(grain: 1))])),
        isNotNull,
      );
      final t = resolveRound(
        atAct(s),
        orders: {
          0: [Contribute(ProjectType.seaWall, ResourceBag.of(stone: 9, timber: 1))],
        },
      );
      final wall = t.projects[ProjectType.seaWall]!;
      expect(wall.trueLevel, 1);
      expect(wall.trueProgress, ResourceBag.of(stone: 4));
      expect(t.players[0].res, ResourceBag.of(stone: 2));
    });

    test('the Rite of Restoration happens once per round, the rest keep their resources', () {
      final s = sandbox(res: Rules.restorationCost());
      s.collapse = 5;
      final t = resolveRound(
        atAct(s),
        orders: {
          0: const [Restore()],
          1: const [Restore()],
        },
      );
      expect(t.collapse, 4);
      final restorers = t.players.where((p) => p.honor == Rules.restorationHonor).toList();
      expect(restorers.length, 1);
      final other = t.players[restorers.single.id == 0 ? 1 : 0];
      expect(other.res, Rules.restorationCost());
    });

    test('a Rotten Pledge raises the pledged level only, and the strike exposes the rot', () {
      final s = sandbox(res: ResourceBag.of(stone: 5, timber: 5));
      s.players[2].loyalty = Loyalty.salvager;
      final coast = coastalLand(s).first.hex;
      var t = resolveRound(
        atAct(s),
        orders: {
          2: [RottenPledge(ProjectType.seaWall, ResourceBag.of(stone: 3, timber: 1))],
        },
      );
      final wall = t.projects[ProjectType.seaWall]!;
      expect(wall.pledgedLevel, 1);
      expect(wall.trueLevel, 0);
      expect(t.players[2].rottenPledgeUsed, isTrue);
      t = resolveRound(atAct(t, card: const DisasterCard(DisasterType.flood, 1), targets: [coast]));
      final after = t.projects[ProjectType.seaWall]!;
      expect(after.crumbled, isTrue);
      expect(after.pledgedLevel, 0);
      expect(after.pledgedBy.keys, contains(2));
      expect(t.collapse, 1, reason: 'the fake level did not protect');
    });
  });
}
