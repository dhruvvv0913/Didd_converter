import 'dart:convert';

import '../engine/engine.dart';
import '../model/actions.dart';
import '../model/game_state.dart';

/// A full match record: the config plus every action, in order. Because the engine is
/// deterministic, replaying it rebuilds every intermediate state exactly.
class Replay {
  Replay(this.config, this.actions, {this.meta = const {}});

  factory Replay.fromJson(Map<String, dynamic> j) => Replay(
        GameConfig.fromJson((j['config'] as Map).cast<String, dynamic>()),
        [for (final a in j['actions'] as List<dynamic>) GameAction.fromJson((a as Map).cast<String, dynamic>())],
        meta: (j['meta'] as Map?)?.cast<String, Object?>() ?? const {},
      );

  factory Replay.decode(String source) => Replay.fromJson(jsonDecode(source) as Map<String, dynamic>);

  final GameConfig config;
  final List<GameAction> actions;

  /// Free-form notes (bot kinds, engine version, failure reason...).
  final Map<String, Object?> meta;

  /// Replays the match. [onState] sees the state after every action (index -1 = new game).
  GameState run({void Function(int index, GameState state)? onState}) {
    var s = Engine.newGame(config);
    onState?.call(-1, s);
    for (var i = 0; i < actions.length; i++) {
      s = Engine.apply(s, actions[i]);
      onState?.call(i, s);
    }
    return s;
  }

  Map<String, Object?> toJson() => {
        'format': 'stormbound-replay/1',
        'config': config.toJson(),
        if (meta.isNotEmpty) 'meta': meta,
        'actions': [for (final a in actions) a.toJson()],
      };

  String encode() => jsonEncode(toJson());
}
