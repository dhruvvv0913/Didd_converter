import 'dart:convert';

import 'package:stormbound_client/core/game_core.dart';
import 'package:test/test.dart';

/// Through real JSON text, as it travels over the network.
GameState roundTrip(GameState s) => GameState.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>);

void main() {
  for (final players in [3, 5]) {
    test('every state of a $players-player match survives JSON and keeps playing identically', () {
      final config = GameConfig(seed: 900 + players, playerNames: [for (var i = 0; i < players; i++) 'P$i']);
      final report = MatchRunner(
        config: config,
        bots: [for (var i = 0; i < players; i++) BotKind.heuristic.create(i, i)],
      ).run();
      expect(report.ok, isTrue);
      final actions = report.replay.actions;
      var real = Engine.newGame(config);
      for (var i = 0; i < actions.length; i++) {
        final copy = roundTrip(real);
        expect(copy.toJson(), real.toJson(), reason: 'state before action $i');
        final next = Engine.apply(real, actions[i]);
        expect(Engine.apply(copy, actions[i]).toJson(), next.toJson(), reason: 'action $i (${actions[i].type})');
        real = next;
      }
      expect(real.isOver, isTrue);
      expect(roundTrip(real).result!.toJson(), real.result!.toJson());
    });
  }

  test('a player view survives JSON', () {
    final config = GameConfig(seed: 3, playerNames: ['A', 'B', 'C', 'D']);
    var s = Engine.newGame(config);
    final bots = [for (var i = 0; i < 4; i++) BotKind.heuristic.create(i, i)];
    while (s.round < 4) {
      GameAction? action;
      for (final b in bots) {
        action = b.decide(PlayerView.of(s, b.seat, includeLog: false));
        if (action != null && Engine.validate(s, action) == null) break;
        action = null;
      }
      s = Engine.apply(s, action ?? const EndPhase());
    }
    final view = PlayerView.of(s, 2);
    final copy = PlayerView.fromJson(jsonDecode(jsonEncode(view.toJson())) as Map<String, dynamic>);
    expect(copy.toJson(), view.toJson());
    expect(copy.viewer, 2);
    expect(copy.me.res, view.me.res);
  });

  test('actions from a web browser decode even when a 0 arrives as -0.0', () {
    // A web build's JSON encoder writes a negative zero as "-0.0" (tapping a tile in the
    // middle column did this): the server must still read it as the whole number 0.
    final place = GameAction.fromJson(
      jsonDecode('{"type":"placeStart","player":1.0,"hex":[-0.0,2]}') as Map<String, dynamic>,
    );
    expect(place, isA<PlaceStart>().having((a) => a.hex, 'hex', const Hex(0, 2)).having((a) => a.player, 'player', 1));
    final trade =
        GameAction.fromJson(
              jsonDecode(
                    '{"type":"proposeTrade","player":0,"to":2.0,"give":{"timber":1.0},"get":{"stone":-0.0},"giveCures":0.0}',
                  )
                  as Map<String, dynamic>,
            )
            as ProposeTrade;
    expect([trade.to, trade.give[Resource.timber], trade.giveCures, trade.getCures], [2, 1, 0, 0]);
    expect(jsonEncode(const Hex(0, -3).toJson()), '[0,-3]');
  });
}
