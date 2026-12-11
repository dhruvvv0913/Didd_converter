import '../content/enums.dart';
import '../content/rules.dart';
import '../core/hex.dart';
import '../core/resources.dart';
import '../core/rng.dart';
import '../engine/engine.dart';
import '../engine/queries.dart';
import '../model/actions.dart';
import '../model/game_state.dart';
import '../view/player_view.dart';
import 'bot.dart';

/// Plays random (often silly, sometimes illegal) actions. Used to fuzz the engine:
/// whatever it does, the rules must never crash or break an invariant.
class RandomBot extends Bot {
  RandomBot(super.seat, int seed) : _rng = Rng(seed * 131 + seat * 104729 + 7);

  final Rng _rng;
  String _phaseKey = '';
  int _actions = 0;
  int _limit = 0;

  @override
  String get kind => 'random';

  @override
  GameAction? decide(PlayerView view) {
    final s = view.state;
    final key = '${s.round}:${s.phase.name}:${s.draftIndex}:${s.placementIndex}';
    if (key != _phaseKey) {
      _phaseKey = key;
      _actions = 0;
      _limit = 1 + _rng.nextInt(6);
    }
    final me = view.me;
    switch (s.phase) {
      case Phase.factionDraft:
        if (s.draftOrder[s.draftIndex] != seat) return null;
        final free = Faction.values.where((f) => s.players.every((p) => p.faction != f)).toList();
        return PickFaction(seat, _rng.pick(free));
      case Phase.objectives:
        if (me.objective != null) return null;
        return KeepObjective(seat, _rng.pick(me.dealtObjectives));
      case Phase.placement:
        final step = s.placementOrder[s.placementIndex];
        if (step.player != seat) return null;
        return PlaceStart(seat, _rng.pick(startSites(s, seat, settlement: step.settlement)));
      case Phase.forecast:
        if (_actions++ >= _limit || _rng.chance(50)) return null;
        return _forecastAction(s);
      case Phase.negotiate:
        final vote = s.vote;
        if (vote != null && vote.voters.contains(seat) && !vote.votes.containsKey(seat)) {
          return CastVote(seat, yes: _rng.nextBool());
        }
        if (_actions++ >= _limit) return me.ready ? null : Ready(seat);
        return _negotiateAction(view);
      case Phase.act:
        if (s.submittedActs.containsKey(seat)) return null;
        return SubmitAct(seat, _actAttempt(view));
      case Phase.gameOver:
        return null;
    }
  }

  @override
  void rejected(GameAction action, String reason) {
    // Retry with nothing next time so Act always completes.
    if (action is SubmitAct) _forceEmptyAct = true;
  }

  bool _forceEmptyAct = false;

  Hex _randomTile(GameState s) => _rng.pick(s.tiles.keys.toList()..sort());

  int _other(GameState s) {
    final others = [
      for (var i = 0; i < s.playerCount; i++)
        if (i != seat) i,
    ];
    return _rng.pick(others);
  }

  ResourceBag _randomBag(ResourceBag from, int max) {
    final b = ResourceBag();
    final n = _rng.nextInt(max + 1);
    for (var i = 0; i < n; i++) {
      final r = _rng.pick(Resource.values);
      if (from[r] > b[r]) b[r]++;
    }
    return b;
  }

  GameAction? _forecastAction(GameState s) {
    final cur = s.current;
    return switch (_rng.nextInt(4)) {
      0 => Steer(seat, _rng.nextBool() ? 1 : -1),
      1 when cur != null && cur.targets.isNotEmpty => Gust(
        seat,
        _rng.pick(cur.targets),
        _rng.pick(_rng.pick(cur.targets).neighbors),
      ),
      2 => Quarantine(seat, _other(s)),
      _ => Proclaim(seat),
    };
  }

  GameAction? _negotiateAction(PlayerView v) {
    final s = v.state;
    final me = v.me;
    final mine = s.offers.where((o) => o.to == seat).toList();
    switch (_rng.nextInt(8)) {
      case 0 || 1 when mine.isNotEmpty:
        final o = _rng.pick(mine);
        return _rng.chance(70) ? AcceptTrade(seat, o.id) : CancelTrade(seat, o.id);
      case 2:
        return MarketTrade(seat, give: _rng.pick(Resource.basics), get: _rng.pick(Resource.basics));
      case 3:
        return SellObsidian(seat, ResourceBag.single(_rng.pick(Resource.basics), Rules.obsidianSellValue));
      case 4 when _rng.chance(10):
        return Accuse(seat, _other(s));
      default:
        return ProposeTrade(
          seat,
          to: _other(s),
          give: _randomBag(me.res, 3),
          get: ResourceBag.single(_rng.pick(Resource.basics)),
          giveCures: me.cures.isNotEmpty && _rng.chance(20) ? 1 : 0,
          smuggle: me.faction == Faction.mariners && _rng.chance(20),
        );
    }
  }

  List<ActOrder> _actAttempt(PlayerView v) {
    if (_forceEmptyAct) {
      _forceEmptyAct = false;
      return const [];
    }
    final s = v.state;
    final me = v.me;
    final owned = ownedTiles(s, seat).map((t) => t.hex).toList()..sort();
    final orders = <ActOrder>[];
    final n = _rng.nextInt(7);
    final careful = _rng.chance(80);
    for (var i = 0; i < n; i++) {
      final ActOrder o = switch (_rng.nextInt(10)) {
        0 => BuildOutpost(_rng.pick(outpostSites(s, seat).isEmpty ? [_randomTile(s)] : outpostSites(s, seat))),
        1 when owned.isNotEmpty => Upgrade(_rng.pick(owned)),
        2 => Contribute(_rng.pick(ProjectType.values), _randomBag(me.res, 3)),
        3 => const Restore(),
        4 => const UseCure(),
        5 => Brew(1 + _rng.nextInt(2)),
        6 when owned.isNotEmpty => BuildImprovement(_rng.pick(Improvement.values), _rng.pick(owned)),
        7 => ControlledBurn(_randomTile(s)),
        8 => const CastOmen(),
        _ => RottenPledge(_rng.pick(ProjectType.values), _randomBag(me.res, 3)),
      };
      // Usually keep only orders that are still legal together, so resolution gets exercised.
      if (!careful || Engine.validate(s, SubmitAct(seat, [...orders, o])) == null) orders.add(o);
    }
    return orders;
  }
}
