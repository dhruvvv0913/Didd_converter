import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// One step from collapse: any disaster with E >= 1 ends the game.
GameState brink() {
  final s = sandbox(res: ResourceBag.of(timber: 2));
  s.collapse = s.collapseLimit - 1;
  return s;
}

GameState collapseIt(GameState s) {
  final coast = coastalLand(s).take(3).map((t) => t.hex).toList();
  return resolveRound(atAct(s, card: const DisasterCard(DisasterType.earthquake, 1), targets: coast));
}

void main() {
  group('collapse', () {
    test('an unexposed Salvager wins alone', () {
      final s = brink();
      s.players[2].loyalty = Loyalty.salvager;
      s.players[0].honor = 50;
      final t = collapseIt(s);
      expect(t.isOver, isTrue);
      expect(t.result!.collapsed, isTrue);
      expect(t.result!.winners, [2]);
      expect(t.result!.reason, 'salvager');
      expect(checkInvariants(t), isEmpty);
    });

    test('with the Salvager exposed, the most Honor wins', () {
      final s = brink();
      s.players[2]
        ..loyalty = Loyalty.salvager
        ..exposed = true
        ..honor = 99;
      s.players[1].honor = 12;
      s.players[3].honor = 7;
      final t = collapseIt(s);
      expect(t.result!.winners, [1]);
      expect(t.result!.reason, 'honor');
    });

    test('without a Salvager, the most Honor wins', () {
      final s = brink();
      s.players[3].honor = 4;
      final t = collapseIt(s);
      expect(t.result!.winners, [3]);
    });

    test('the game never continues past the collapse limit', () {
      final t = collapseIt(brink());
      expect(t.phase, Phase.gameOver);
      expect(Engine.validate(t, const EndPhase()), isNotNull);
    });
  });

  group('survival', () {
    GameState finalRound() {
      final s = sandbox(res: ResourceBag.of(grain: 5));
      s.round = s.rounds;
      s.schedule.clear();
      s.projects[ProjectType.seaWall]!
        ..trueLevel = 2
        ..pledgedLevel = 2;
      return s;
    }

    test('the highest Legacy among Islanders wins after round 12', () {
      final s = finalRound();
      final land = inlandLand(s).take(4).map((t) => t.hex).toList();
      build(s, 0, land[0], level: 3);
      build(s, 1, land[1], level: 2);
      final t = resolveRound(atAct(s));
      expect(t.isOver, isTrue);
      expect(t.result!.collapsed, isFalse);
      expect(t.result!.winners, [0]);
      expect(t.result!.reason, 'legacy');
    });

    test('the Salvager cannot win if the island survives', () {
      final s = finalRound();
      final land = inlandLand(s).take(2).map((t) => t.hex).toList();
      build(s, 0, land[0], level: 3);
      build(s, 1, land[1], level: 1);
      s.players[0].loyalty = Loyalty.salvager;
      final t = resolveRound(atAct(s));
      expect(t.result!.winners, [1]);
    });

    test('Honor converts to Legacy, ties are broken by Honor', () {
      final s = finalRound();
      final land = inlandLand(s).take(2).map((t) => t.hex).toList();
      build(s, 0, land[0], level: 2);
      build(s, 1, land[1], level: 2);
      s.players[1].honor = Rules.honorPerLegacy - 1;
      final t = resolveRound(atAct(s));
      expect(t.result!.winners, [1]);
      expect(t.result!.scores[1]!.honorLegacy, 0);
    });

    test('everyone is revealed at the end', () {
      final t = resolveRound(atAct(finalRound()));
      expect(events(t, 'reveal').length, t.playerCount);
      expect(events(t, 'reveal').every((e) => e.visibleTo == null), isTrue);
    });
  });

  group('accusations', () {
    GameState negotiating() {
      final s = sandbox();
      s.phase = Phase.negotiate;
      for (final p in s.players) {
        p.honor = 10;
      }
      return s;
    }

    test('exposing the Salvager', () {
      var s = negotiating();
      s.players[2].loyalty = Loyalty.salvager;
      s = Engine.apply(s, const Accuse(0, 2));
      expect(s.vote!.voters, isNot(contains(2)));
      expect(s.vote!.votes[0], isTrue);
      s = Engine.apply(s, const CastVote(1, yes: true));
      s = Engine.apply(s, const CastVote(3, yes: false));
      expect(s.vote, isNull);
      expect(s.players[2].exposed, isTrue);
      expect(s.players[2].honor, 0);
      expect(checkInvariants(s), isEmpty);
    });

    test('a passed vote against a loyal Islander costs the accuser and clears the accused', () {
      var s = negotiating();
      s = Engine.apply(s, const Accuse(0, 1));
      s = Engine.apply(s, const CastVote(2, yes: true));
      s = Engine.apply(s, const CastVote(3, yes: true));
      expect(s.players[0].honor, 10 - Rules.wrongAccusationPenalty);
      expect(s.players[1].honor, 10 + Rules.wronglyAccusedBonus);
      expect(s.players[1].cleared, isTrue);
    });

    test('a failed vote costs the accuser a little', () {
      var s = negotiating();
      s = Engine.apply(s, const Accuse(0, 1));
      s = Engine.apply(s, const CastVote(2, yes: false));
      s = Engine.apply(s, const CastVote(3, yes: false));
      expect(s.players[0].honor, 10 - Rules.failedAccusationPenalty);
      expect(s.players[1].honor, 10);
    });

    test('one accusation per round and one per player per game', () {
      var s = negotiating();
      s = Engine.apply(s, const Accuse(0, 1));
      expect(Engine.validate(s, const Accuse(2, 3)), isNotNull, reason: 'vote in progress');
      s = Engine.apply(s, const CastVote(2, yes: false));
      s = Engine.apply(s, const CastVote(3, yes: false));
      expect(Engine.validate(s, const Accuse(2, 3)), isNotNull, reason: 'already one this round');
      s.accusationThisRound = false;
      expect(Engine.validate(s, const Accuse(0, 3)), isNotNull, reason: 'player 0 already accused');
      expect(Engine.validate(s, const Accuse(2, 3)), isNull);
    });
  });
}
