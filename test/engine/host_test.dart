import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

GameConfig cfg(int players, {int seed = 1}) =>
    GameConfig(seed: seed, playerNames: [for (var i = 0; i < players; i++) 'P$i']);

void main() {
  test('an all-bot host plays a whole match by itself', () {
    final host = MatchHost(cfg(4, seed: 12), [for (var i = 0; i < 4; i++) BotKind.heuristic.create(i, i)]);
    host.runAutomatic();
    expect(host.state.isOver, isTrue);
    expect(checkInvariants(host.state), isEmpty);
    expect(Replay(host.state.config, host.actions).run().toJson(), host.state.toJson());
  });

  test('the host waits for humans and rejects moves for other seats', () {
    final host = MatchHost(cfg(3), [null, BotKind.heuristic.create(1, 1), BotKind.heuristic.create(2, 2)]);
    host.runAutomatic();
    expect(host.state.isOver, isFalse);
    expect(host.nextAutomatic(), isNull);
    expect(host.needsInput(0), isTrue);
    expect(host.submit(0, const Ready(1)), 'It is not your seat.');
    expect(host.submit(0, const EndPhase()), isNotNull);
  });

  test('timeouts alone can finish a match nobody plays (everyone went idle)', () {
    final host = MatchHost(cfg(5, seed: 4), List.filled(5, null));
    var guard = 0;
    while (!host.state.isOver && guard++ < 500) {
      host.forceEndPhase();
    }
    expect(host.state.isOver, isTrue);
    expect(checkInvariants(host.state), isEmpty);
  });

  test('a bot can take over a seat mid-game and hand it back', () {
    final host = MatchHost(cfg(3, seed: 8), [null, BotKind.heuristic.create(1, 1), BotKind.heuristic.create(2, 2)]);
    host.runAutomatic();
    final round = host.state.round;
    host.setBot(0, BotKind.heuristic.create(0, 0));
    host.runAutomatic(limit: 200);
    expect(host.state.round > round || host.state.phase != Phase.factionDraft, isTrue);
    host.setBot(0, null);
    host.runAutomatic();
    expect(host.isHuman(0), isTrue);
    expect(host.state.isOver || host.needsInput(0), isTrue);
  });

  test('forecast is finished per seat and resets each round', () {
    final host = MatchHost(cfg(3, seed: 2), [null, BotKind.heuristic.create(1, 1), BotKind.heuristic.create(2, 2)]);
    final me = BotKind.heuristic.create(0, 0);
    while (host.state.phase != Phase.forecast) {
      host.runAutomatic();
      final a = me.decide(host.viewFor(0));
      if (a != null) host.submit(0, a);
    }
    expect(host.forecastFinished(0), isFalse);
    expect(host.finishForecast(0), isTrue);
    expect(host.finishForecast(0), isFalse);
    host.runAutomatic();
    expect(host.state.phase, Phase.negotiate);
  });
}
