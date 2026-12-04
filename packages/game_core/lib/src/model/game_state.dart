import '../content/enums.dart';
import '../content/rules.dart';
import '../core/hex.dart';
import '../core/resources.dart';
import 'actions.dart';

Map<String, dynamic> _map(Object? o) => (o as Map).cast<String, dynamic>();
ResourceBag _bag(Object? o) => ResourceBag.fromJson(_map(o));
Map<int, int> _intMap(Object? o) => {for (final e in _map(o).entries) int.parse(e.key): e.value as int};
List<int> _ints(Object? o) => [for (final x in o as List<dynamic>) x as int];
Hex? _hex(Object? o) => o == null ? null : Hex.fromJson(o as List<dynamic>);

/// Settings fixed at the start of a match.
class GameConfig {
  GameConfig({
    required this.seed,
    required this.playerNames,
    bool? relevantDisasters,
    int? rounds,
    int? collapseLimit,
    bool? omenInCalm,
  })  : relevantDisasters = relevantDisasters ?? Rules.relevantDisastersByDefault(playerNames.length),
        rounds = rounds ?? Rules.defaultRounds,
        collapseLimit = collapseLimit ?? Rules.collapseLimit(playerNames.length, rounds ?? Rules.defaultRounds),
        omenInCalm = omenInCalm ?? Rules.omenInCalmByDefault(playerNames.length);

  /// Settings missing from a saved match take the values the game had before they existed,
  /// so old replays rebuild exactly.
  factory GameConfig.fromJson(Map<String, dynamic> j) {
    final names = [for (final n in j['players'] as List<dynamic>) n as String];
    return GameConfig(
      seed: j['seed'] as int,
      playerNames: names,
      relevantDisasters: j['relevantDisasters'] as bool? ?? false,
      rounds: j['rounds'] as int? ?? 12,
      collapseLimit: j['collapseLimit'] as int? ?? const {3: 15, 4: 12, 5: 9}[names.length],
      omenInCalm: j['omenInCalm'] as bool? ?? true,
    );
  }

  final int seed;
  final List<String> playerNames;

  /// The disaster deck holds only disasters that a faction in play profits from or fears
  /// (GDD 9.1). Their defenses are the only ones built, plus the Sea Wall for the Tide Rise.
  final bool relevantDisasters;

  /// Match length in rounds (12, 16 or 20; GDD 11).
  final int rounds;

  /// Collapse at which the island sinks.
  final int collapseLimit;

  /// Whether the Salvager may cast an Omen in the Calm era.
  final bool omenInCalm;

  int get playerCount => playerNames.length;

  Map<String, Object?> toJson() => {
        'seed': seed,
        'players': playerNames,
        'relevantDisasters': relevantDisasters,
        'rounds': rounds,
        'collapseLimit': collapseLimit,
        'omenInCalm': omenInCalm,
      };
}

class Tile {
  Tile(this.hex, this.terrain);

  factory Tile.fromJson(Map<String, dynamic> j) =>
      Tile(Hex.fromJson(j['hex'] as List<dynamic>), Terrain.values.byName(j['terrain'] as String))
        ..owner = j['owner'] as int?
        ..level = j['level'] as int? ?? 0
        ..stilt = j['stilt'] as bool? ?? false
        ..cracked = j['cracked'] as bool? ?? false
        ..ruined = j['ruined'] as bool? ?? false
        ..fireproof = j['fireproof'] as bool? ?? false
        ..smolderRound = j['smolderRound'] as int? ?? -1
        ..siltRound = j['siltRound'] as int? ?? -1;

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

  factory Player.fromJson(Map<String, dynamic> j) {
    final faction = j['faction'] as String?;
    final objective = j['objective'] as String?;
    return Player(j['id'] as int, j['name'] as String)
      ..faction = faction == null ? null : Faction.values.byName(faction)
      ..loyalty = Loyalty.values.byName(j['loyalty'] as String)
      ..exposed = j['exposed'] as bool
      ..cleared = j['cleared'] as bool? ?? false
      ..dealtObjectives = [for (final o in j['dealtObjectives'] as List<dynamic>) Objective.values.byName(o as String)]
      ..objective = objective == null ? null : Objective.values.byName(objective)
      ..res = _bag(j['res'])
      ..cures = _ints(j['cures'])
      ..honor = j['honor'] as int
      ..infected = j['infected'] as bool
      ..everInfected = j['everInfected'] as bool
      ..improvements = {
        for (final e in _map(j['improvements']).entries)
          Improvement.values.byName(e.key): Hex.fromJson(e.value as List<dynamic>),
      }
      ..abilityEra = j['abilityEra'] as int
      ..omenEra = j['omenEra'] as int
      ..rottenPledgeUsed = j['rottenPledgeUsed'] as bool
      ..hasAccused = j['hasAccused'] as bool
      ..ready = j['ready'] as bool
      ..restoredRound = j['restoredRound'] as int
      ..aidHonorRound = j['aidHonorRound'] as int? ?? -1
      ..aidHonorThisRound = j['aidHonorThisRound'] as int? ?? 0
      ..steeredRound = j['steeredRound'] as int? ?? -1
      ..hitRound = j['hitRound'] as int
      ..knownForecastRounds = _ints(j['knownForecastRounds']).toSet()
      ..tradesByRound = j['tradesByRound'] == null ? {} : _intMap(j['tradesByRound'])
      ..tradesCompleted = j['tradesCompleted'] as int
      ..topContributorCount = j['topContributorCount'] as int
      ..lostBuildingToDisaster = j['lostBuildingToDisaster'] as bool
      ..rebuiltCount = j['rebuiltCount'] as int
      ..thriveCount = j['thriveCount'] as int
      ..cycloneDamageToOthers = j['cycloneDamageToOthers'] as int
      ..brewedCuresUsed = j['brewedCuresUsed'] as int
      ..honorEarned = j['honorEarned'] as int
      ..buildingsLost = j['buildingsLost'] as int;
  }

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
        'aidHonorRound': aidHonorRound,
        'aidHonorThisRound': aidHonorThisRound,
        'steeredRound': steeredRound,
        'hitRound': hitRound,
        'knownForecastRounds': (knownForecastRounds.toList()..sort()),
        'tradesByRound': {for (final e in tradesByRound.entries) '${e.key}': e.value},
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

  factory DisasterCard.fromJson(Map<String, dynamic> j) => DisasterCard(
        DisasterType.values.byName(j['type'] as String),
        j['severity'] as int,
        ominous: j['ominous'] as bool? ?? false,
      );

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

  factory ActiveDisaster.fromJson(Map<String, dynamic> j) => ActiveDisaster(
        DisasterCard.fromJson(_map(j['card'])),
        [for (final h in j['targets'] as List<dynamic>) Hex.fromJson(h as List<dynamic>)],
      )
        ..cycloneDirection = j['cycloneDirection'] as int? ?? 0
        ..cycloneLane = j['cycloneLane'] as int? ?? 0
        ..omen = j['omen'] as bool? ?? false;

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
        if (cycloneDirection != 0) 'cycloneDirection': cycloneDirection,
        if (cycloneLane != 0) 'cycloneLane': cycloneLane,
        if (omen) 'omen': true,
      };
}

/// A shared defense. "Pledged" is what everyone sees; "true" is what actually protects.
class Project {
  Project(this.type);

  factory Project.fromJson(Map<String, dynamic> j) => Project(ProjectType.values.byName(j['type'] as String))
    ..trueLevel = j['trueLevel'] as int
    ..trueProgress = _bag(j['trueProgress'])
    ..pledgedLevel = j['pledgedLevel'] as int
    ..pledgedProgress = _bag(j['pledgedProgress'])
    ..contributors = _intMap(j['contributors'])
    ..pledgedBy = _intMap(j['pledgedBy'])
    ..crumbled = j['crumbled'] as bool? ?? false;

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

  factory TradeOffer.fromJson(Map<String, dynamic> j) => TradeOffer(
        id: j['id'] as int,
        from: j['from'] as int,
        to: j['to'] as int,
        give: _bag(j['give']),
        get: _bag(j['get']),
        giveCures: j['giveCures'] as int? ?? 0,
        getCures: j['getCures'] as int? ?? 0,
        smuggle: j['smuggle'] as bool? ?? false,
        forecast: j['forecast'] as bool? ?? false,
      );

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

  factory Vote.fromJson(Map<String, dynamic> j) =>
      Vote(accuser: j['accuser'] as int, accused: j['accused'] as int, voters: _ints(j['voters']))
        ..votes = {for (final e in _map(j['votes']).entries) int.parse(e.key): e.value as bool};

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

  factory GameEvent.fromJson(Map<String, dynamic> j) => GameEvent(
        j['round'] as int,
        j['kind'] as String,
        j['text'] as String,
        visibleTo: j['to'] == null ? null : _ints(j['to']).toSet(),
      );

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

  factory ScoreBreakdown.fromJson(Map<String, dynamic> j) => ScoreBreakdown(
        buildings: j['buildings'] as int,
        observatory: j['observatory'] as int,
        honorLegacy: j['honorLegacy'] as int,
        factionGoal: j['factionGoal'] as int,
        objective: j['objective'] as int,
      );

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

  factory GameResult.fromJson(Map<String, dynamic> j) => GameResult(
        collapsed: j['collapsed'] as bool,
        winners: _ints(j['winners']),
        reason: j['reason'] as String,
        scores: {
          for (final e in _map(j['scores']).entries) int.parse(e.key): ScoreBreakdown.fromJson(_map(e.value)),
        },
      );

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

  /// Rebuilds a state from [toJson]. `GameState.fromJson(s.toJson())` behaves exactly like `s`.
  factory GameState.fromJson(Map<String, dynamic> j) {
    final tiles = [for (final t in j['tiles'] as List<dynamic>) Tile.fromJson(_map(t))];
    final projects = [for (final p in j['projects'] as List<dynamic>) Project.fromJson(_map(p))];
    final previous = j['previousStrike'] as String?;
    return GameState(
      config: GameConfig.fromJson(_map(j['config'])),
      tiles: {for (final t in tiles) t.hex: t},
      players: [for (final p in j['players'] as List<dynamic>) Player.fromJson(_map(p))],
      collapseLimit: j['collapseLimit'] as int,
    )
      ..phase = Phase.values.byName(j['phase'] as String)
      ..round = j['round'] as int
      ..collapse = j['collapse'] as int
      ..draftOrder = _ints(j['draftOrder'])
      ..draftIndex = j['draftIndex'] as int
      ..placementOrder = [
        for (final p in j['placementOrder'] as List<dynamic>)
          (player: _map(p)['player'] as int, settlement: _map(p)['settlement'] as bool),
      ]
      ..placementIndex = j['placementIndex'] as int
      ..schedule = {
        for (final e in _map(j['schedule']).entries) int.parse(e.key): DisasterCard.fromJson(_map(e.value)),
      }
      ..current = j['current'] == null ? null : ActiveDisaster.fromJson(_map(j['current']))
      ..previousStrike = previous == null ? null : DisasterType.values.byName(previous)
      ..droughtRemaining = j['droughtRemaining'] as int
      ..pendingLava = _hex(j['pendingLava'])
      ..projects = {for (final p in projects) p.type: p}
      ..observatory = _hex(j['observatory'])
      ..offers = [for (final o in j['offers'] as List<dynamic>) TradeOffer.fromJson(_map(o))]
      ..nextOfferId = j['nextOfferId'] as int
      ..vote = j['vote'] == null ? null : Vote.fromJson(_map(j['vote']))
      ..accusationThisRound = j['accusationThisRound'] as bool
      ..quarantined = j['quarantined'] as int?
      ..submittedActs = {
        for (final e in _map(j['submittedActs']).entries)
          int.parse(e.key): [for (final o in e.value as List<dynamic>) ActOrder.fromJson(_map(o))],
      }
      ..log = [for (final e in j['log'] as List<dynamic>) GameEvent.fromJson(_map(e))]
      ..rngState = j['rngState'] as int
      ..result = j['result'] == null ? null : GameResult.fromJson(_map(j['result']));
  }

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
  int get era => Rules.eraOf(round, rounds);

  /// Rounds in this match.
  int get rounds => config.rounds;
  bool get isEraEnd => Rules.isEraEnd(round, rounds);
  bool get isTideRound => Rules.isTideRound(round, rounds);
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
