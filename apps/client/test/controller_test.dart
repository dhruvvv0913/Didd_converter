import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/game_core.dart';
import 'package:stormbound_client/src/dev_launch.dart';
import 'package:stormbound_client/src/game_controller.dart';

/// Plays the human seats of [c] with heuristic bots, the way a person would through the UI:
/// only ever as the current viewer, and only with [GameController.perform].
int playOut(GameController c, {void Function()? afterStep}) {
  final helpers = {for (final h in c.humans) h: BotKind.heuristic.create(h, c.setup.seed + 100 + h)};
  var steps = 0;
  while (!c.state.isOver) {
    steps++;
    if (steps > 6000) fail('No progress: ${c.state.phase} in round ${c.state.round}');
    if (c.handoffPending) {
      c.acknowledgeHandoff();
      continue;
    }
    expect(c.humans, contains(c.viewer));
    expect(c.viewerMustAct, isTrue, reason: 'Viewer ${c.viewer} idle in ${c.state.phase}, round ${c.state.round}');
    final bot = helpers[c.viewer]!;
    final action = bot.decide(c.view);
    if (action == null) {
      if (c.state.phase == Phase.forecast) {
        c.finishForecast();
      } else {
        fail('Helper for ${c.viewer} has nothing to do in ${c.state.phase}');
      }
    } else {
      final error = c.perform(action);
      if (error != null) bot.rejected(action, error);
    }
    afterStep?.call();
  }
  return steps;
}

void main() {
  for (final players in [3, 4, 5]) {
    test('a solo game against ${players - 1} bots runs to the end', () {
      final c = GameController(MatchSetup.solo(players: players, seed: 40 + players), botDelay: Duration.zero)..start();
      playOut(c, afterStep: () => expect(checkInvariants(c.state), isEmpty));
      expect(c.state.result, isNotNull);
      expect(c.state.result!.winners, isNotEmpty);
      expect(c.actions.whereType<PlayerAction>().where((a) => a.player == 0), isNotEmpty);
      c.dispose();
    });
  }

  test('pass and play hands the device between humans and never strands one', () {
    final c = GameController(MatchSetup.passAndPlay(humans: 3, players: 4, seed: 99), botDelay: Duration.zero)..start();
    final viewers = <int>{};
    var handoffs = 0;
    playOut(c, afterStep: () {
      viewers.add(c.viewer);
      if (c.handoffPending) handoffs++;
    });
    expect(viewers, {0, 1, 2});
    expect(handoffs, greaterThan(10));
    expect(c.state.isOver, isTrue);
    c.dispose();
  });

  test('perform rejects actions for another seat and illegal actions', () {
    final c = GameController(MatchSetup.solo(players: 3, seed: 5), botDelay: Duration.zero)..start();
    expect(c.perform(const Ready(1)), 'It is not your seat.');
    expect(c.perform(const Ready(0)), isNotNull); // not negotiating yet
    c.dispose();
  });

  test('a replay of the controller actions reproduces the match', () {
    final c = GameController(MatchSetup.solo(players: 4, seed: 2024), botDelay: Duration.zero)..start();
    playOut(c);
    final replay = Replay(c.state.config, c.actions);
    final again = Replay.decode(replay.encode()).run();
    expect(again.toJson(), c.state.toJson());
    c.dispose();
  });

  for (final passAndPlay in [false, true]) {
    test('a ${passAndPlay ? 'pass and play' : 'solo'} match saved mid-way restores exactly and plays on', () {
      final setup = passAndPlay
          ? MatchSetup.passAndPlay(humans: 2, players: 4, seed: 91)
          : MatchSetup.solo(players: 4, seed: 91, name: 'Asha');
      final c = GameController(setup, botDelay: Duration.zero)..start();
      addTearDown(c.dispose);
      autoPlayHumans(c, 100000, untilRound: 5, untilPhase: Phase.act);
      final saved = c.saveJson();

      final back = GameController.restore(saved, botDelay: Duration.zero)!;
      addTearDown(back.dispose);
      expect(back.state.toJson(), c.state.toJson());
      expect(back.setup.names, setup.names);
      expect(back.humans, c.humans);
      expect(back.handoffPending, passAndPlay);
      back.start();
      autoPlayHumans(back, 100000);
      expect(back.state.isOver, isTrue);
      expect(checkInvariants(back.state), isEmpty);
    });
  }

  test('a save that does not fit the rules any more is refused, not half-loaded', () {
    expect(GameController.restore('not json'), isNull);
    expect(GameController.restore('{"version": 99}'), isNull);
    final c = GameController(MatchSetup.solo(players: 3, seed: 5), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    autoPlayHumans(c, 100000, untilRound: 2);
    final broken = c.saveJson().replaceFirst('"seed":5', '"seed":6'); // its two halves disagree
    expect(GameController.restore(broken), isNull);
    final other = c.saveJson().replaceAll('"seed":5', '"seed":6'); // a different island
    expect(GameController.restore(other), isNull);
  });

  test('a long match keeps its length through a save; older saves keep their old rules', () {
    final c = GameController(MatchSetup.solo(players: 3, seed: 5, rounds: 16), botDelay: Duration.zero)..start();
    addTearDown(c.dispose);
    expect([c.state.config.rounds, c.state.collapseLimit], [16, 15]);
    autoPlayHumans(c, 100000, untilRound: 2);
    final back = GameController.restore(c.saveJson())!;
    addTearDown(back.dispose);
    expect(back.state.config.rounds, 16);
    expect(back.state.round, c.state.round);

    // A save from before match settings existed: no "config", so the rules of that time apply
    // (3 players: full deck, Collapse limit 15) and its actions replay exactly.
    final old = GameController(
      MatchSetup.solo(players: 3, seed: 5),
      botDelay: Duration.zero,
      config: GameConfig.fromJson({'seed': 5, 'players': MatchSetup.solo(players: 3, seed: 5).names}),
    )..start();
    addTearDown(old.dispose);
    autoPlayHumans(old, 100000, untilRound: 2);
    final json = (jsonDecode(old.saveJson()) as Map<String, dynamic>)..remove('config');
    final restored = GameController.restore(jsonEncode(json))!;
    addTearDown(restored.dispose);
    expect([restored.state.collapseLimit, restored.state.config.relevantDisasters], [15, false]);
    expect(restored.state.round, old.state.round);
  });

  test('pass and play uses the typed names, and fills blanks', () {
    final setup = MatchSetup.passAndPlay(humans: 3, players: 4, seed: 1, humanNames: ['Asha', ' ', 'Ben ']);
    expect(setup.names, ['Asha', 'Player 2', 'Ben', 'Kai (bot)']);
  });
}
