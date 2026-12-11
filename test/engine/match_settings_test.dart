import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('defaults for new matches, and the rules old saves were played under', () {
    final three = config(players: 3);
    expect([three.rounds, three.collapseLimit, three.omenInCalm, three.relevantDisasters], [12, 14, false, true]);
    final four = config(players: 4);
    expect([four.rounds, four.collapseLimit, four.omenInCalm, four.relevantDisasters], [12, 12, true, false]);
    // Long matches allow 1 more Collapse.
    expect(GameConfig(seed: 1, playerNames: ['a', 'b', 'c'], rounds: 16).collapseLimit, 15);
    expect(GameConfig(seed: 1, playerNames: ['a', 'b', 'c', 'd', 'e'], rounds: 20).collapseLimit, 10);

    final old = GameConfig.fromJson({
      'seed': 1,
      'players': ['a', 'b', 'c'],
    });
    expect([old.rounds, old.collapseLimit, old.omenInCalm, old.relevantDisasters], [12, 15, true, false]);
    final back = GameConfig.fromJson(GameConfig(seed: 2, playerNames: ['a', 'b', 'c'], rounds: 20).toJson());
    expect([back.rounds, back.collapseLimit, back.omenInCalm, back.relevantDisasters], [20, 15, false, true]);
  });

  test('eras stretch with the match length, and every era ends with a Feeding', () {
    String eras(int rounds) => [for (var r = 1; r <= rounds; r++) Rules.eraOf(r, rounds)].join();
    expect(eras(12), '000111112222');
    expect(eras(16), '0001111111222222');
    expect(eras(20), '00011111111122222222');
    for (final rounds in Rules.roundOptions) {
      final ends = [
        for (var r = 1; r <= rounds; r++)
          if (Rules.isEraEnd(r, rounds)) r,
      ];
      expect(ends, [3, Rules.tideStart(rounds) - 1, rounds]);
    }
  });

  test('a long match has a disaster every round from 3, growing stronger after round 12', () {
    for (final rounds in [16, 20]) {
      for (var seed = 1; seed <= 20; seed++) {
        final s = Engine.newGame(GameConfig(seed: seed, playerNames: ['a', 'b', 'c', 'd'], rounds: rounds));
        expect(s.schedule.keys.toList()..sort(), [for (var r = 3; r <= rounds; r++) r]);
        for (final MapEntry(key: r, value: card) in s.schedule.entries) {
          final base = Rules.severityForRound(r, rounds)!;
          expect(card.severity, base + Rules.escalation(r), reason: 'round $r of $rounds');
        }
        expect(s.collapseLimit, 13);
      }
    }
  });

  test('bots play long matches to the end', () {
    for (final players in [3, 5]) {
      final cfg = GameConfig(seed: 31 + players, playerNames: [for (var i = 0; i < players; i++) 'P$i'], rounds: 20);
      final report = MatchRunner(
        config: cfg,
        bots: [for (var i = 0; i < players; i++) BotKind.heuristic.create(i, cfg.seed)],
        checkInvariants: true,
      ).run();
      expect(report.ok, isTrue);
      expect(report.illegalActions, 0);
      expect(report.state.isOver, isTrue);
      if (!report.state.result!.collapsed) expect(report.state.round, 20);
    }
  });

  test('with 3 players the Salvager cannot cast an Omen in the Calm era', () {
    final s = atAct(sandbox(players: 3), card: const DisasterCard(DisasterType.drought, 1))..round = 3;
    s.players[1].loyalty = Loyalty.salvager;
    expect(s.era, 0);
    expect(Engine.validate(s, SubmitAct(1, [const CastOmen()])), contains('Calm'));
    final later = atAct(s.copy()..round = 4, card: const DisasterCard(DisasterType.drought, 2));
    expect(Engine.validate(later, SubmitAct(1, [const CastOmen()])), isNull);
  });
}
