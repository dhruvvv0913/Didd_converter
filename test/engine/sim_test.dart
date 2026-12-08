import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

MatchReport play(int seed, int players, BotKind Function(int seat) kind) => MatchRunner(
      config: config(seed: seed, players: players),
      bots: [for (var p = 0; p < players; p++) kind(p).create(p, seed)],
    ).run();

void main() {
  for (final n in [3, 4, 5]) {
    test('$n players: heuristic bots finish cleanly', () {
      for (var seed = 1; seed <= 25; seed++) {
        final r = play(seed, n, (_) => BotKind.heuristic);
        expect(r.error, isNull, reason: 'seed $seed: ${r.error}\n${r.stackTrace}');
        expect(r.violations, isEmpty, reason: 'seed $seed');
        expect(r.state.isOver, isTrue);
        expect(r.state.result!.winners, isNotEmpty);
      }
    });

    test('$n players: random bots cannot break the engine', () {
      for (var seed = 100; seed < 125; seed++) {
        final r = play(seed, n, (p) => p.isEven ? BotKind.random : BotKind.heuristic);
        expect(r.error, isNull, reason: 'seed $seed: ${r.error}\n${r.stackTrace}');
        expect(r.violations, isEmpty, reason: 'seed $seed');
      }
    });
  }

  test('matches are deterministic and replays rebuild them exactly', () {
    final a = play(9, 4, (_) => BotKind.heuristic);
    final b = play(9, 4, (_) => BotKind.heuristic);
    expect(b.state.toJson().toString(), a.state.toJson().toString());

    final decoded = Replay.decode(a.replay.encode());
    expect(decoded.actions.length, a.replay.actions.length);
    expect(decoded.run().toJson().toString(), a.state.toJson().toString());
  });

  test('a whole match plays out identically on every platform (VM and web)', () {
    final s = play(2024, 5, (_) => BotKind.heuristic).state;
    final fingerprint = [
      s.round,
      s.collapse,
      ...s.result!.winners,
      for (final p in s.players) p.honor,
      for (final p in s.players) p.res.total,
      s.log.length,
    ].join(',');
    expect(fingerprint, _matchFingerprint);
  });

  test('every action survives a JSON round trip', () {
    final r = play(3, 5, (p) => p.isEven ? BotKind.random : BotKind.heuristic);
    for (final a in r.replay.actions) {
      expect(GameAction.fromJson(a.toJson()).toJson(), a.toJson());
    }
  });

  test('end-of-match highlights match the public record', () {
    for (var seed = 1; seed <= 12; seed++) {
      final r = play(seed, 4, (_) => BotKind.heuristic);
      final s = r.state;
      final h = matchHighlights(s);
      expect(h, isNotEmpty, reason: 'seed $seed');
      // The Collapse the log reports adds up to the final Collapse, less any Rites of Restoration.
      final added = collapseByRound(s).values.fold(0, (a, b) => a + b);
      expect(added, greaterThanOrEqualTo(s.collapse), reason: 'seed $seed');
      final trader = h.where((x) => x.title == 'Busiest trader').firstOrNull;
      if (trader != null) {
        final most = s.players.map((p) => p.tradesCompleted).reduce((a, b) => a > b ? a : b);
        for (final id in trader.players) {
          expect(s.players[id].tradesCompleted, most);
        }
      }
    }
  });
}

/// Recorded on the Dart VM; must be identical when compiled to JavaScript.
const _matchFingerprint = '12,5,3,27,48,46,35,5,2,9,17,17,12,576';
