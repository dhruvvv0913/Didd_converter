import 'package:stormbound_client/core/game_core.dart';

GameConfig config({int seed = 1, int players = 4}) =>
    GameConfig(seed: seed, playerNames: [for (var i = 0; i < players; i++) 'P$i']);

GameState newGame({int seed = 1, int players = 4}) => Engine.newGame(config(seed: seed, players: players));

/// Plays setup with automatic choices, ending at round 1's Forecast.
GameState pastSetup({int seed = 1, int players = 4}) {
  var s = newGame(seed: seed, players: players);
  while (s.phase == Phase.factionDraft || s.phase == Phase.objectives || s.phase == Phase.placement) {
    s = Engine.apply(s, const EndPhase());
  }
  return s;
}

/// A controlled test state: setup done, factions fixed, nobody is the Salvager,
/// all buildings removed, every player holding [res].
GameState sandbox({int seed = 1, int players = 4, ResourceBag? res, List<Faction>? factions}) {
  final s = pastSetup(seed: seed, players: players).copy();
  final fs = factions ?? Faction.values.take(players).toList();
  for (final p in s.players) {
    p
      ..faction = fs[p.id]
      ..loyalty = Loyalty.islander
      ..objective = null
      ..res = (res ?? ResourceBag()).copy()
      ..cures = [];
  }
  for (final t in s.tiles.values) {
    t
      ..owner = null
      ..level = 0;
  }
  s.previousStrike = null;
  s.schedule.removeWhere((r, _) => r <= 4);
  return s;
}

/// Puts [s] into the Act phase with [card] (or no disaster) striking [targets].
GameState atAct(GameState s, {DisasterCard? card, List<Hex> targets = const []}) {
  final t = s.copy()
    ..phase = Phase.act
    ..offers.clear()
    ..vote = null
    ..submittedActs.clear();
  t.current = card == null ? null : ActiveDisaster(card, List.of(targets));
  return t;
}

/// Everyone submits [orders] (default: nothing), which resolves the round.
GameState resolveRound(GameState s, {Map<int, List<ActOrder>> orders = const {}}) {
  var t = s;
  for (var p = 0; p < s.playerCount; p++) {
    t = Engine.apply(t, SubmitAct(p, orders[p] ?? const []));
  }
  return t;
}

/// Gives [player] a building of [level] on [hex].
void build(GameState s, int player, Hex hex, {int level = 1}) {
  s.tiles[hex]!
    ..owner = player
    ..level = level
    ..ruined = false;
}

Iterable<Tile> coastalLand(GameState s) =>
    s.tiles.values.where((t) => t.isLand && t.terrain != Terrain.volcano && isCoastal(s, t.hex));

Iterable<Tile> inlandLand(GameState s) =>
    s.tiles.values.where((t) => t.isLand && t.terrain != Terrain.volcano && !isCoastal(s, t.hex));

/// Public log lines of one kind from the given round onwards.
List<GameEvent> events(GameState s, String kind, {int? round}) => [
      for (final e in s.log)
        if (e.kind == kind && (round == null || e.round == round)) e,
    ];
