import '../content/enums.dart';
import '../core/hex.dart';
import '../core/resources.dart';

/// Everything that can change a game. Players send these; the host sends [EndPhase].
sealed class GameAction {
  const GameAction();

  /// The acting player, or null for system actions.
  int? get actor;

  String get type;

  Map<String, Object?> toJson();

  static GameAction fromJson(Map<String, dynamic> j) {
    int p() => jsonInt(j['player']);
    Hex h(String k) => Hex.fromJson(j[k] as List<dynamic>);
    ResourceBag bag(String k) => ResourceBag.fromJson((j[k] as Map).cast<String, dynamic>());
    return switch (j['type'] as String) {
      'endPhase' => const EndPhase(),
      'pickFaction' => PickFaction(p(), Faction.values.byName(j['faction'] as String)),
      'keepObjective' => KeepObjective(p(), Objective.values.byName(j['objective'] as String)),
      'placeStart' => PlaceStart(p(), h('hex')),
      'steer' => Steer(p(), jsonInt(j['shift'])),
      'gust' => Gust(p(), h('from'), h('to')),
      'quarantine' => Quarantine(p(), jsonInt(j['target'])),
      'proclaim' => Proclaim(p()),
      'proposeTrade' => ProposeTrade(
          p(),
          to: jsonInt(j['to']),
          give: bag('give'),
          get: bag('get'),
          giveCures: jsonIntOr(j['giveCures'], 0),
          getCures: jsonIntOr(j['getCures'], 0),
          smuggle: j['smuggle'] as bool? ?? false,
          forecast: j['forecast'] as bool? ?? false,
        ),
      'acceptTrade' => AcceptTrade(p(), jsonInt(j['offer'])),
      'cancelTrade' => CancelTrade(p(), jsonInt(j['offer'])),
      'marketTrade' => MarketTrade(
          p(),
          give: Resource.values.byName(j['give'] as String),
          get: Resource.values.byName(j['get'] as String),
        ),
      'sellObsidian' => SellObsidian(p(), bag('get')),
      'accuse' => Accuse(p(), jsonInt(j['target'])),
      'vote' => CastVote(p(), yes: j['yes'] as bool),
      'ready' => Ready(p()),
      'submitAct' => SubmitAct(p(), [
          for (final o in j['orders'] as List<dynamic>) ActOrder.fromJson((o as Map).cast<String, dynamic>()),
        ]),
      final t => throw FormatException('Unknown action type: $t'),
    };
  }
}

/// Host/system: the current phase's timer ran out (or everyone is done).
class EndPhase extends GameAction {
  const EndPhase();
  @override
  int? get actor => null;
  @override
  String get type => 'endPhase';
  @override
  Map<String, Object?> toJson() => {'type': type};
}

sealed class PlayerAction extends GameAction {
  const PlayerAction(this.player);
  final int player;
  @override
  int get actor => player;
}

// ---- Setup ------------------------------------------------------------------

class PickFaction extends PlayerAction {
  const PickFaction(super.player, this.faction);
  final Faction faction;
  @override
  String get type => 'pickFaction';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'faction': faction.name};
}

class KeepObjective extends PlayerAction {
  const KeepObjective(super.player, this.objective);
  final Objective objective;
  @override
  String get type => 'keepObjective';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'objective': objective.name};
}

/// Place a starting Settlement (first pass) or Outpost (second pass).
class PlaceStart extends PlayerAction {
  const PlaceStart(super.player, this.hex);
  final Hex hex;
  @override
  String get type => 'placeStart';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'hex': hex.toJson()};
}

// ---- Forecast phase ---------------------------------------------------------

/// Stormcallers: move the forecast Cyclone's path sideways by [shift] lanes.
class Steer extends PlayerAction {
  const Steer(super.player, this.shift);
  final int shift;
  @override
  String get type => 'steer';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'shift': shift};
}

/// Stormcallers (once per era): swap a target tile with a neighbouring eligible tile.
class Gust extends PlayerAction {
  const Gust(super.player, this.from, this.to);
  final Hex from;
  final Hex to;
  @override
  String get type => 'gust';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'from': from.toJson(), 'to': to.toJson()};
}

/// Healers (once per era): the target can't trade this round.
class Quarantine extends PlayerAction {
  const Quarantine(super.player, this.target);
  final int target;
  @override
  String get type => 'quarantine';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'target': target};
}

/// Observatory owner: publish the verified forecast to everyone.
class Proclaim extends PlayerAction {
  const Proclaim(super.player);
  @override
  String get type => 'proclaim';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player};
}

// ---- Negotiate phase ---------------------------------------------------------

class ProposeTrade extends PlayerAction {
  ProposeTrade(
    super.player, {
    required this.to,
    required this.give,
    required this.get,
    this.giveCures = 0,
    this.getCures = 0,
    this.smuggle = false,
    this.forecast = false,
  });
  final int to;
  final ResourceBag give;
  final ResourceBag get;
  final int giveCures;
  final int getCures;

  /// Mariners' once-per-era Smuggle.
  final bool smuggle;

  /// The proposer (Observatory owner) also sells their private forecast.
  final bool forecast;

  @override
  String get type => 'proposeTrade';
  @override
  Map<String, Object?> toJson() => {
        'type': type,
        'player': player,
        'to': to,
        'give': give.toJson(),
        'get': get.toJson(),
        if (giveCures != 0) 'giveCures': giveCures,
        if (getCures != 0) 'getCures': getCures,
        if (smuggle) 'smuggle': true,
        if (forecast) 'forecast': true,
      };
}

class AcceptTrade extends PlayerAction {
  const AcceptTrade(super.player, this.offerId);
  final int offerId;
  @override
  String get type => 'acceptTrade';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'offer': offerId};
}

/// Decline (receiver) or withdraw (proposer) an offer.
class CancelTrade extends PlayerAction {
  const CancelTrade(super.player, this.offerId);
  final int offerId;
  @override
  String get type => 'cancelTrade';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'offer': offerId};
}

/// Trade 3 of [give] to the bank for 1 of [get].
class MarketTrade extends PlayerAction {
  const MarketTrade(super.player, {required this.give, required this.get});
  final Resource give;
  final Resource get;
  @override
  String get type => 'marketTrade';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'give': give.name, 'get': get.name};
}

/// Sell 1 Obsidian to the bank for 2 basic resources described by [get].
class SellObsidian extends PlayerAction {
  const SellObsidian(super.player, this.get);
  final ResourceBag get;
  @override
  String get type => 'sellObsidian';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'get': get.toJson()};
}

class Accuse extends PlayerAction {
  const Accuse(super.player, this.target);
  final int target;
  @override
  String get type => 'accuse';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'target': target};
}

class CastVote extends PlayerAction {
  const CastVote(super.player, {required this.yes});
  final bool yes;
  @override
  String get type => 'vote';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player, 'yes': yes};
}

/// Done negotiating. When everyone is ready, the phase ends early.
class Ready extends PlayerAction {
  const Ready(super.player);
  @override
  String get type => 'ready';
  @override
  Map<String, Object?> toJson() => {'type': type, 'player': player};
}

// ---- Act phase ----------------------------------------------------------------

/// A player's secret list of orders for this round's Act phase.
class SubmitAct extends PlayerAction {
  const SubmitAct(super.player, this.orders);
  final List<ActOrder> orders;
  @override
  String get type => 'submitAct';
  @override
  Map<String, Object?> toJson() => {
        'type': type,
        'player': player,
        'orders': [for (final o in orders) o.toJson()],
      };
}

sealed class ActOrder {
  const ActOrder();
  String get type;
  Map<String, Object?> toJson();

  static ActOrder fromJson(Map<String, dynamic> j) {
    Hex h() => Hex.fromJson(j['hex'] as List<dynamic>);
    ResourceBag bag() => ResourceBag.fromJson((j['bag'] as Map).cast<String, dynamic>());
    ProjectType pt() => ProjectType.values.byName(j['project'] as String);
    return switch (j['type'] as String) {
      'buildOutpost' => BuildOutpost(h()),
      'refugeeOutpost' => RefugeeOutpost(h()),
      'tunnel' => Tunnel(h()),
      'upgrade' => Upgrade(h()),
      'buildImprovement' => BuildImprovement(Improvement.values.byName(j['improvement'] as String), h()),
      'buildObservatory' => BuildObservatory(h()),
      'contribute' => Contribute(pt(), bag()),
      'restore' => const Restore(),
      'useCure' => const UseCure(),
      'hospitalCure' => HospitalCure(bag()),
      'brew' => Brew(jsonInt(j['count'])),
      'controlledBurn' => ControlledBurn(h()),
      'omen' => const CastOmen(),
      'rottenPledge' => RottenPledge(pt(), bag()),
      final t => throw FormatException('Unknown order type: $t'),
    };
  }
}

sealed class _HexOrder extends ActOrder {
  const _HexOrder(this.hex);
  final Hex hex;
  @override
  Map<String, Object?> toJson() => {'type': type, 'hex': hex.toJson()};
}

class BuildOutpost extends _HexOrder {
  const BuildOutpost(super.hex);
  @override
  String get type => 'buildOutpost';
}

/// Free Outpost for a player who has lost every building.
class RefugeeOutpost extends _HexOrder {
  const RefugeeOutpost(super.hex);
  @override
  String get type => 'refugeeOutpost';
}

/// Deepminers (once per era): Outpost on any Mountain tile.
class Tunnel extends _HexOrder {
  const Tunnel(super.hex);
  @override
  String get type => 'tunnel';
}

class Upgrade extends _HexOrder {
  const Upgrade(super.hex);
  @override
  String get type => 'upgrade';
}

class BuildObservatory extends _HexOrder {
  const BuildObservatory(super.hex);
  @override
  String get type => 'buildObservatory';
}

/// Ashborn (once per era).
class ControlledBurn extends _HexOrder {
  const ControlledBurn(super.hex);
  @override
  String get type => 'controlledBurn';
}

class BuildImprovement extends ActOrder {
  const BuildImprovement(this.improvement, this.hex);
  final Improvement improvement;
  final Hex hex;
  @override
  String get type => 'buildImprovement';
  @override
  Map<String, Object?> toJson() => {'type': type, 'improvement': improvement.name, 'hex': hex.toJson()};
}

class Contribute extends ActOrder {
  const Contribute(this.project, this.bag);
  final ProjectType project;
  final ResourceBag bag;
  @override
  String get type => 'contribute';
  @override
  Map<String, Object?> toJson() => {'type': type, 'project': project.name, 'bag': bag.toJson()};
}

/// Salvager (once per game): looks like a contribution, adds nothing real.
class RottenPledge extends ActOrder {
  const RottenPledge(this.project, this.bag);
  final ProjectType project;
  final ResourceBag bag;
  @override
  String get type => 'rottenPledge';
  @override
  Map<String, Object?> toJson() => {'type': type, 'project': project.name, 'bag': bag.toJson()};
}

class Restore extends ActOrder {
  const Restore();
  @override
  String get type => 'restore';
  @override
  Map<String, Object?> toJson() => {'type': type};
}

class UseCure extends ActOrder {
  const UseCure();
  @override
  String get type => 'useCure';
  @override
  Map<String, Object?> toJson() => {'type': type};
}

/// Pay 3 Food at a Hospital (level 1+) to cure yourself.
class HospitalCure extends ActOrder {
  const HospitalCure(this.bag);
  final ResourceBag bag;
  @override
  String get type => 'hospitalCure';
  @override
  Map<String, Object?> toJson() => {'type': type, 'bag': bag.toJson()};
}

/// Healers: brew [count] Cures.
class Brew extends ActOrder {
  const Brew(this.count);
  final int count;
  @override
  String get type => 'brew';
  @override
  Map<String, Object?> toJson() => {'type': type, 'count': count};
}

/// Salvager (once per era): +1 Severity to this round's disaster.
class CastOmen extends ActOrder {
  const CastOmen();
  @override
  String get type => 'omen';
  @override
  Map<String, Object?> toJson() => {'type': type};
}

/// Reads a whole number from decoded JSON. A web build sends every number as a JavaScript
/// double, and a computed 0 may arrive as `-0.0`, which a plain `as int` would refuse.
int jsonInt(Object? v) => (v as num).toInt();
int jsonIntOr(Object? v, int fallback) => v == null ? fallback : jsonInt(v);
