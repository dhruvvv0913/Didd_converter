import 'dart:math' as math;

import '../content/enums.dart';
import '../content/rules.dart';
import '../core/hex.dart';
import '../core/resources.dart';
import '../core/rng.dart';
import '../model/actions.dart';
import '../model/game_state.dart';
import 'map_gen.dart';
import 'queries.dart';

part 'setup.dart';
part 'round.dart';
part 'trade.dart';
part 'act.dart';
part 'strike.dart';
part 'scoring.dart';

class IllegalActionException implements Exception {
  IllegalActionException(this.message);
  final String message;
  @override
  String toString() => 'IllegalActionException: $message';
}

/// The rules engine. Pure: [apply] returns a new state and never mutates its input.
abstract final class Engine {
  static GameState newGame(GameConfig config) => _newGame(config);

  /// Null if [action] is legal in [state], otherwise a human-readable reason.
  static String? validate(GameState state, GameAction action) {
    if (state.isOver) return 'The game is over.';
    if (action is PlayerAction && (action.player < 0 || action.player >= state.playerCount)) {
      return 'Unknown player ${action.player}.';
    }
    return switch (action) {
      EndPhase() => null,
      final PickFaction a => _validatePickFaction(state, a),
      final KeepObjective a => _validateKeepObjective(state, a),
      final PlaceStart a => _validatePlaceStart(state, a),
      final Steer a => _validateSteer(state, a),
      final Gust a => _validateGust(state, a),
      final Quarantine a => _validateQuarantine(state, a),
      final Proclaim a => _validateProclaim(state, a),
      final ProposeTrade a => _validatePropose(state, a),
      final AcceptTrade a => _validateAccept(state, a),
      final CancelTrade a => _validateCancel(state, a),
      final MarketTrade a => _validateMarket(state, a),
      final SellObsidian a => _validateSellObsidian(state, a),
      final Accuse a => _validateAccuse(state, a),
      final CastVote a => _validateVote(state, a),
      final Ready a => _validateReady(state, a),
      final SubmitAct a => _validateSubmitAct(state, a),
    };
  }

  /// What [order] would cost [player] right now (for previews in the app).
  static ResourceBag orderCost(GameState state, int player, ActOrder order) =>
      _orderCost(state, state.players[player], order);

  /// Applies a legal [action]. Throws [IllegalActionException] otherwise.
  static GameState apply(GameState state, GameAction action) {
    final error = validate(state, action);
    if (error != null) throw IllegalActionException(error);
    final s = state.copy();
    final c = _Ctx(s, Rng(s.rngState));
    switch (action) {
      case EndPhase():
        _endPhase(c);
      case final PickFaction a:
        _pickFaction(c, a.player, a.faction);
      case final KeepObjective a:
        _keepObjective(c, a.player, a.objective);
      case final PlaceStart a:
        _placeStart(c, a.player, a.hex);
      case final Steer a:
        _steer(c, a);
      case final Gust a:
        _gust(c, a);
      case final Quarantine a:
        _quarantine(c, a);
      case final Proclaim a:
        _proclaim(c, a.player);
      case final ProposeTrade a:
        _propose(c, a);
      case final AcceptTrade a:
        _accept(c, a.offerId);
      case final CancelTrade a:
        _cancel(c, a);
      case final MarketTrade a:
        _market(c, a);
      case final SellObsidian a:
        _sellObsidian(c, a);
      case final Accuse a:
        _accuse(c, a);
      case final CastVote a:
        _vote(c, a);
      case final Ready a:
        _ready(c, a.player);
      case final SubmitAct a:
        _submitAct(c, a);
    }
    s.rngState = c.rng.state;
    return s;
  }
}

class _Ctx {
  _Ctx(this.s, this.rng);
  final GameState s;
  final Rng rng;

  void log(String kind, String text, {Set<int>? to}) => s.log.add(GameEvent(s.round, kind, text, visibleTo: to));

  String name(int player) => s.players[player].name;
}
