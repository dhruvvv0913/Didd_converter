import '../content/enums.dart';
import '../content/rules.dart';
import '../core/hex.dart';
import '../core/resources.dart';
import 'actions.dart';

/// Settings fixed at the start of a match.
class GameConfig {
  GameConfig({required this.seed, required this.playerNames});

  factory GameConfig.fromJson(Map<String, dynamic> j) => GameConfig(
        seed: j['seed'] as int,
        playerNames: [for (final n in j['players'] as List<dynamic>) n as String],
      );

  final int seed;
  final List<String> playerNames;

  int get playerCount => playerNames.length;

  Map<String, Object?> toJson() => {'seed': seed, 'players': playerNames};
}

class Tile {
  Tile(this.hex, this.terrain);

  final Hex hex;
  Terrain terrain;

  /// Owner of the building on this tile. Null when there is no building.
  int? owner;

  /// 0 empty, 1 Outpost, 2 Settlement, 3 Citadel.
  int level = 0;

  /// A Mariners' building that survived its tile sinking.
  bool stilt = false;

  /// Shaken by an Earthquake: sinks first in the next Flood.
  bool cracked = false;

  /// A building here was destroyed and nothing has been built since.
  bool ruined = false;

  /// Can never burn (Controlled Burn).
  bool fireproof = false;

  /// Produces nothing in this round (burned or cooling lava).
  int smolderRound = -1;

  /// Fields produce double in this round (silt from a nearby flood).
  int siltRound = -1;

  bool get hasBuilding => level > 0;
  bool get isLand => terrain.isLand;

  Tile copy() => Tile(hex, terrain)
    ..owner = owner
    ..level = level
    ..stilt = stilt
    ..cracked = cracked
    ..ruined = ruined
    ..fireproof = fireproof
    ..smolderRound = smolderRound
    ..siltRound = siltRound;

  Map<String, Object?> toJson() => {
        'hex': hex.toJson(),
        'terrain': terrain.name,
        if (owner != null) 'owner': owner,
        if (level != 0) 'level': level,
        if (stilt) 'stilt': true,
        if (cracked) 'cracked': true,
        if (ruined) 'ruined': true,
        if (fireproof) 'fireproof': true,
        if (smolderRound >= 0) 'smolderRound': smolderRound,
        if (siltRound >= 0) 'siltRound': siltRound,
      };
}

class Player {
  Player(this.id, this.name);

  final int id;
  final String name;
  Faction? faction;
  Loyalty loyalty = Loyalty.islander;
  bool exposed = false;

  /// A failed-but-passed accusation proved this player is a loyal Islander (public).
  bool cleared = false;
  List<Objective> dealtObjectives = [];
  Objective? objective;
  ResourceBag res = ResourceBag();

  /// One entry per Cure held: the id of the player who brewed it (-1 if unknown).
  List<int> cures = [];
  int honor = 0;
  bool infected = false;
  bool everInfected = false;
  Map<Improvement, Hex> improvements = {};

  /// Era index in which the faction's active ability was last used.
  int abilityEra = -1;
  int omenEra = -1;
  bool rottenPledgeUsed = false;
  bool hasAccused = false;

  // Round-scoped state.
  bool ready = false;
  int restoredRound = -1;
  int aidHonorRound = -1;
  int aidHonorThisRound = 0;
  int steeredRound = -1;

  /// Round in which a disaster last destroyed or downgraded one of this player's buildings.
  int hitRound = -1;

  /// Rounds whose disaster card this player has been shown (bought or proclaimed forecasts).
  Set<int> knownForecastRounds = {};

  // Statistics (objectives, goals, end screen).
  Map<int, int> tradesByRound = {};
  int tradesCompleted = 0;
  int topContributorCount = 0;
  bool lostBuildingToDisaster = false;
  int rebuiltCount = 0;
  int thriveCount = 0;
  int cycloneDamageToOthers = 0;

  /// Healers only: Cures this player brewed that someone used.
  int brewedCuresUsed = 0;
  int honorEarned = 0;
  int buildingsLost = 0;

  bool get isActiveSalvager => loyalty == Loyalty.salvager && !exposed;
  int get storageLimit =>
      improvements.containsKey(Improvement.warehouse) ? Rules.warehouseStorageLimit : Rules.storageLimit;

  Player copy() => Player(id, name)
    ..faction = faction
    ..loyalty = loyalty
    ..exposed = exposed
    ..cleared = cleared
    ..dealtObjectives = List.of(dealtObjectives)
    ..objective = objective
    ..res = res.copy()
    ..cures = List.of(cures)
    ..honor = honor
    ..infected = infected
    ..everInfected = everInfected
    ..improvements = Map.of(improvements)
    ..abilityEra = abilityEra
    ..omenEra = omenEra
    ..rottenPledgeUsed = rottenPledgeUsed
    ..hasAccused = hasAccused
    ..ready = ready
    ..restoredRound = restoredRound
    ..aidHonorRound = aidHonorRound
    ..aidHonorThisRound = aidHonorThisRound
    ..steeredRound = steeredRound
    ..hitRound = hitRound
    ..knownForecastRounds = Set.of(knownForecastRounds)
    ..tradesByRound = Map.of(tradesByRound)
    ..tradesCompleted = tradesCompleted
    ..topContributorCount = topContributorCount
    ..lostBuildingToDisaster = lostBuildingToDisaster
    ..rebuiltCount = rebuiltCount
    ..thriveCount = thriveCount
    ..cycloneDamageToOthers = cycloneDamageToOthers
    ..brewedCuresUsed = brewedCuresUsed
    ..honorEarned = honorEarned
    ..buildingsLost = buildingsLost;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'faction': faction?.name,
        'loyalty': loyalty.name,
        'exposed': exposed,
        if (cleared) 'cleared': true,
        'dealtObjectives': [for (final o in dealtObjectives) o.name],
        'objective': objective?.name,
        'res': res.toJson(),
        'cures': cures,
        'honor': honor,
        'infected': infected,
        'everInfected': everInfected,
        'improvements': {for (final e in improvements.entries) e.key.name: e.value.toJson()},
        'abilityEra': abilityEra,
        'omenEra': omenEra,
        'rottenPledgeUsed': rottenPledgeUsed,
        'hasAccused': hasAccused,
        'ready': ready,
        'restoredRound': restoredRound,
        'hitRound': hitRound,
        'knownForecastRounds': (knownForecastRounds.toList()..sort()),
        'tradesCompleted': tradesCompleted,
        'topContributorCount': topContributorCount,
        'lostBuildingToDisaster': lostBuildingToDisaster,
        'rebuiltCount': rebuiltCount,
        'thriveCount': thriveCount,
        'cycloneDamageToOthers': cycloneDamageToOthers,
        'brewedCuresUsed': brewedCuresUsed,
        'honorEarned': honorEarned,
        'buildingsLost': buildingsLost,
      };
}

/// One card of the disaster deck.
class DisasterCard {
  const DisasterCard(this.type, this.severity, {this.ominous = false});

  final DisasterType type;
  final int severity;

  /// Hidden +1 Severity, revealed at the Strike.
  final bool ominous;

  DisasterCard withOminous() => DisasterCard(type, severity, ominous: true);
  DisasterCard withoutOminous() => DisasterCard(type, severity);

  Map<String, Object?> toJson() => {'type': type.name, 'severity': severity, if (ominous) 'ominous': true};

  @override
  bool operator ==(Object other) =>
      other is DisasterCard && other.type == type && other.severity == severity && other.ominous == ominous;

  @override
  int get hashCode => Object.hash(type, severity, ominous);

  @override
  String toString() => '${type.label} S$severity${ominous ? ' (ominous)' : ''}';
}

/// This round's forecast disaster, with its target list.
class ActiveDisaster {
  ActiveDisaster(this.card, this.targets);

  final DisasterCard card;

  /// Ordered target tiles; the first E (or 2E for cyclones) are hit.
  List<Hex> targets;
  int cycloneDirection = 0;
  int cycloneLane = 0;

  /// The Salvager secretly cast an Omen this round.
  bool omen = false;

  ActiveDisaster copy() => ActiveDisaster(card, List.of(targets))
    ..cycloneDirection = cycloneDirection
    ..cycloneLane = cycloneLane
    ..omen = omen;

  Map<String, Object?> toJson() => {
        'card': card.toJson(),
        'targets': [for (final h in targets) h.toJson()],
        if (card.type == DisasterType.cyclone) 'cycloneDirection': cycloneDirection,
        if (card.type == DisasterType.cyclone) 'cycloneLane': cycloneLane,
        if (omen) 'omen': true,
      };
}

/// A shared defense. "Pledged" is what everyone sees; "true" is what actually protects.
class Project {
  Project(this.type);

  final ProjectType type;
  int trueLevel = 0;
  ResourceBag trueProgress = ResourceBag();
  int pledgedLevel = 0;
  ResourceBag pledgedProgress = ResourceBag();

  /// Honor value contributed by each player toward the current pledged level.
  Map<int, int> contributors = {};

  /// Honor value each player has ever pledged to this project (public: pledges are announced).
  Map<int, int> pledgedBy = {};

  /// A strike revealed that the true level is below the pledged level (public).
  bool crumbled = false;

  /// What is still needed to complete the next pledged level (empty when maxed).
  ResourceBag get pledgedRemaining => pledgedLevel >= ProjectType.maxLevel
      ? ResourceBag()
      : Rules.projectCost(type, pledgedLevel) - pledgedProgress;

  Project copy() => Project(type)
    ..trueLevel = trueLevel
    ..trueProgress = trueProgress.copy()
    ..pledgedLevel = pledgedLevel
    ..pledgedProgress = pledgedProgress.copy()
    ..contributors = Map.of(contributors)
    ..pledgedBy = Map.of(pledgedBy)
    ..crumbled = crumbled;

  Map<String, Object?> toJson() => {
        'type': type.name,
        'trueLevel': trueLevel,
        'trueProgress': trueProgress.toJson(),
        'pledgedLevel': pledgedLevel,
        'pledgedProgress': pledgedProgress.toJson(),
        'contributors': {for (final e in contributors.entries) '${e.key}': e.value},
        'pledgedBy': {for (final e in pledgedBy.entries) '${e.key}': e.value},
        if (crumbled) 'crumbled': true,
      };
}

class TradeOffer {
  TradeOffer({
    required this.id,
    required this.from,
    required this.to,
    required this.give,
    required this.get,
    this.giveCures = 0,
    this.getCures = 0,
    this.smuggle = false,
    this.forecast = false,
  });

  final int id;
  final int from;
  final int to;
  final ResourceBag give;
  final ResourceBag get;
  final int giveCures;
  final int getCures;
  final bool smuggle;
  final bool forecast;

  bool get isGift => get.isEmpty && getCures == 0;

  TradeOffer copy() => TradeOffer(
        id: id,
        from: from,
        to: to,
        give: give.copy(),
        get: get.copy(),
        giveCures: giveCures,
        getCures: getCures,
        smuggle: smuggle,
        forecast: forecast,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'from': from,
        'to': to,
        'give': give.toJson(),
        'get': get.toJson(),
        if (giveCures != 0) 'giveCures': giveCures,
        if (getCures != 0) 'getCures': getCures,
        if (smuggle) 'smuggle': true,
        if (forecast) 'forecast': true,
      };
}

/// An open accusation vote.
class Vote {
  Vote({required this.accuser, required this.accused, required this.voters});

  final int accuser;
  final int accused;
  final List<int> voters;
  Map<int, bool> votes = {};

  Vote copy() => Vote(accuser: accuser, accused: accused, voters: List.of(voters))..votes = Map.of(votes);

  Map<String, Object?> toJson() => {
        'accuser': accuser,
        'accused': accused,
        'voters': voters,
        'votes': {for (final e in votes.entries) '${e.key}': e.value},
      };
}

/// A line in the match log. [visibleTo] null means everyone can see it.
class GameEvent {
  const GameEvent(this.round, this.kind, this.text, {this.visibleTo});

  final int round;
  final String kind;
  final String text;
  final Set<int>? visibleTo;

  bool visibleFor(int player) => visibleTo == null || visibleTo!.contains(player);

  Map<String, Object?> toJson() => {
        'round': round,
        'kind': kind,
        'text': text,
        if (visibleTo != null) 'to': (visibleTo!.toList()..sort()),
      };

  @override
  String toString() => '[R$round $kind] $text';
}

class ScoreBreakdown {
  ScoreBreakdown({
    required this.buildings,
    required this.observatory,
    required this.honorLegacy,
    required this.factionGoal,
    required this.objective,
  });

  final int buildings;
  final int observatory;
  final int honorLegacy;
  final int factionGoal;
  final int objective;

  int get total => buildings + observatory + honorLegacy + factionGoal + objective;

  Map<String, Object?> toJson() => {
        'buildings': buildings,
        'observatory': observatory,
        'honorLegacy': honorLegacy,
        'factionGoal': factionGoal,
        'objective': objective,
        'total': total,
      };
}

class GameResult {
  GameResult({required this.collapsed, required this.winners, required this.reason, required this.scores});

  /// True if the island collapsed (otherwise it survived the Great Tide).
  final bool collapsed;
  final List<int> winners;
  final String reason;
  final Map<int, ScoreBreakdown> scores;

  bool get salvagerWon => reason == 'salvager';

  Map<String, Object?> toJson() => {
        'collapsed': collapsed,
        'winners': winners,
        'reason': reason,
        'scores': {for (final e in scores.entries) '${e.key}': e.value.toJson()},
      };
}

typedef PlacementStep = ({int player, bool settlement});

/// The complete state of a match. The engine never mutates a state it was given:
/// [Engine.apply] works on a [copy].
class GameState {
  GameState({required this.config, required this.tiles, required this.players, required this.collapseLimit});

  final GameConfig config;
  final Map<Hex, Tile> tiles;
  final List<Player> players;
  final int collapseLimit;

  Phase phase = Phase.factionDraft;
  int round = 0;
  int collapse = 0;

  List<int> draftOrder = [];
  int draftIndex = 0;
  List<PlacementStep> placementOrder = [];
  int placementIndex = 0;

  /// Disaster card for each round that has one (rounds 3-12).
  Map<int, DisasterCard> schedule = {};
  ActiveDisaster? current;

  /// Type of the disaster that struck (E >= 1) in the previous round, for chain reactions.
  DisasterType? previousStrike;
  int droughtRemaining = 0;

  /// Next tile the lava will reach if the Volcano is still flowing.
  Hex? pendingLava;
  Map<ProjectType, Project> projects = {};
  Hex? observatory;

  List<TradeOffer> offers = [];
  int nextOfferId = 1;
  Vote? vote;
  bool accusationThisRound = false;
  int? quarantined;
  Map<int, List<ActOrder>> submittedActs = {};

  List<GameEvent> log = [];
  int rngState = 0;
  GameResult? result;

  int get playerCount => players.length;
  int get era => Rules.eraOf(round);
  bool get isOver => phase == Phase.gameOver;

  int? get observatoryOwner => observatory == null ? null : tiles[observatory!]?.owner;

  Player? get salvager {
    for (final p in players) {
      if (p.loyalty == Loyalty.salvager) return p;
    }
    return null;
  }

  Player? playerWithFaction(Faction f) {
    for (final p in players) {
      if (p.faction == f) return p;
    }
    return null;
  }

  GameState copy() {
    final s = GameState(
      config: config,
      tiles: {for (final e in tiles.entries) e.key: e.value.copy()},
      players: [for (final p in players) p.copy()],
      collapseLimit: collapseLimit,
    )
      ..phase = phase
      ..round = round
      ..collapse = collapse
      ..draftOrder = List.of(draftOrder)
      ..draftIndex = draftIndex
      ..placementOrder = List.of(placementOrder)
      ..placementIndex = placementIndex
      ..schedule = Map.of(schedule)
      ..current = current?.copy()
      ..previousStrike = previousStrike
      ..droughtRemaining = droughtRemaining
      ..pendingLava = pendingLava
      ..projects = {for (final e in projects.entries) e.key: e.value.copy()}
      ..observatory = observatory
      ..offers = [for (final o in offers) o.copy()]
      ..nextOfferId = nextOfferId
      ..vote = vote?.copy()
      ..accusationThisRound = accusationThisRound
      ..quarantined = quarantined
      ..submittedActs = {for (final e in submittedActs.entries) e.key: List.of(e.value)}
      ..log = List.of(log)
      ..rngState = rngState
      ..result = result;
    return s;
  }

  Map<String, Object?> toJson() => {
        'config': config.toJson(),
        'phase': phase.name,
        'round': round,
        'collapse': collapse,
        'collapseLimit': collapseLimit,
        'tiles': [for (final t in tiles.values) t.toJson()],
        'players': [for (final p in players) p.toJson()],
        'draftOrder': draftOrder,
        'draftIndex': draftIndex,
        'placementOrder': [
          for (final p in placementOrder) {'player': p.player, 'settlement': p.settlement},
        ],
        'placementIndex': placementIndex,
        'schedule': {for (final e in schedule.entries) '${e.key}': e.value.toJson()},
        'current': current?.toJson(),
        'previousStrike': previousStrike?.name,
        'droughtRemaining': droughtRemaining,
        'pendingLava': pendingLava?.toJson(),
        'projects': [for (final p in projects.values) p.toJson()],
        'observatory': observatory?.toJson(),
        'offers': [for (final o in offers) o.toJson()],
        'nextOfferId': nextOfferId,
        'vote': vote?.toJson(),
        'accusationThisRound': accusationThisRound,
        'quarantined': quarantined,
        'submittedActs': {
          for (final e in submittedActs.entries) '${e.key}': [for (final o in e.value) o.toJson()],
        },
        'log': [for (final e in log) e.toJson()],
        'rngState': rngState,
        'result': result?.toJson(),
      };
}
