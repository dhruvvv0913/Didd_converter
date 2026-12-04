import '../core/resources.dart';
import 'enums.dart';

/// Every tunable number from docs/GAME_DESIGN_DOCUMENT.md, in one place.
///
/// Change balance here, never inside the rules code.
abstract final class Rules {
  // ---- Players, rounds, eras -------------------------------------------
  static const int minPlayers = 3;
  static const int maxPlayers = 5;
  /// Match length ([GameConfig.rounds]). 12 is the designed game; 16 and 20 are being
  /// play-tested (December 2026, GDD 11).
  static const int defaultRounds = 12;
  static const List<int> roundOptions = [12, 16, 20];

  /// The first Great Tide round of a [rounds]-round match. The Calm is always rounds 1-3;
  /// the Unrest gets 5/9 of the rest: 12 rounds -> Unrest 4-8, Tide 9-12; 16 -> 4-10, 11-16;
  /// 20 -> 4-12, 13-20.
  static int tideStart(int rounds) => 4 + ((rounds - 3) * 5 + 4) ~/ 9;

  /// Extra Severity on round [round]'s disaster in a long match: +1 in every even round after
  /// 12. Without it the island gets safer after round 12, because the defenses are complete
  /// by then; +1 in every round overshoots (simulator, December 2026; GDD 11).
  static int escalation(int round) => round > defaultRounds && round.isEven ? 1 : 0;

  /// 0 = Calm, 1 = Unrest, 2 = Great Tide.
  static int eraOf(int round, int rounds) => round <= 3 ? 0 : (round < tideStart(rounds) ? 1 : 2);
  static bool isEraEnd(int round, int rounds) => round == 3 || round == tideStart(rounds) - 1 || round == rounds;
  static bool isTideRound(int round, int rounds) => round >= tideStart(rounds);
  static const List<String> eraNames = ['Calm', 'Unrest', 'Great Tide'];

  // ---- Collapse ------------------------------------------------------
  /// The default for new matches ([GameConfig.collapseLimit]). 3 players went from 15 to 14
  /// in December 2026, together with the Calm-era Omen ban (GDD 8.3 and 19). Long matches
  /// (more than 12 rounds) get 1 more (simulator, December 2026; GDD 11).
  static int collapseLimit(int players, [int rounds = defaultRounds]) =>
      switch (players) {
        3 => 14,
        4 => 12,
        5 => 9,
        _ => throw ArgumentError.value(players, 'players'),
      } +
      (rounds > defaultRounds ? 1 : 0);

  // ---- Hidden Salvager --------------------------------------------------
  /// Whether the Salvager may cast an Omen in the Calm era (round 3's disaster). Not with 3
  /// players since December 2026, where the Salvager won too often (GDD 19).
  static bool omenInCalmByDefault(int players) => players != 3;

  static int salvagerChancePercent(int players) => switch (players) {
        3 => 50,
        4 => 70,
        5 => 85,
        _ => throw ArgumentError.value(players, 'players'),
      };

  // ---- Economy ------------------------------------------------------------
  static const int storageLimit = 12;
  static const int warehouseStorageLimit = 18;
  static const int marketRate = 3;
  static const int obsidianSellValue = 2;
  static const int maxOpenOffersPerPlayer = 5;

  static ResourceBag startingResources() =>
      ResourceBag.of(timber: 2, stone: 2, grain: 2, fish: 1, coal: 1);

  static ResourceBag factionBonus(Faction f) => switch (f) {
        Faction.deepminers => ResourceBag.of(coal: 2),
        Faction.healers => ResourceBag.of(grain: 1, fish: 1),
        Faction.mariners => ResourceBag.of(fish: 2),
        Faction.stormcallers => ResourceBag.of(timber: 1, stone: 1),
        Faction.ashborn => ResourceBag.of(timber: 2),
      };

  static int factionStartingCures(Faction f) => f == Faction.healers ? 1 : 0;

  // ---- Buildings (index = level: 0 none, 1 Outpost, 2 Settlement, 3 Citadel)
  static const List<String> buildingNames = ['Empty', 'Outpost', 'Settlement', 'Citadel'];
  static const List<int> production = [0, 1, 2, 3];
  static const List<int> obsidianProduction = [0, 1, 1, 2];
  static const List<int> legacy = [0, 1, 2, 4];
  static const List<int> foodUpkeep = [0, 0, 1, 2];

  static ResourceBag outpostCost() => ResourceBag.of(timber: 1, grain: 1);
  static ResourceBag ashbornCheapOutpostCost() => ResourceBag.of(timber: 1);
  static ResourceBag settlementCost() => ResourceBag.of(stone: 2, timber: 1, fish: 1);
  static ResourceBag citadelCost() => ResourceBag.of(stone: 2, coal: 2, obsidian: 1);

  /// Cost to upgrade a building currently at [fromLevel] (1 or 2).
  static ResourceBag upgradeCost(int fromLevel) =>
      fromLevel == 1 ? settlementCost() : citadelCost();

  static ResourceBag improvementCost(Improvement i) => switch (i) {
        Improvement.warehouse => ResourceBag.of(timber: 2, stone: 1),
        Improvement.weatherTower => ResourceBag.of(timber: 1, stone: 2, coal: 1),
      };

  static ResourceBag observatoryCost() => ResourceBag.of(stone: 2, coal: 2, timber: 1);
  static const int observatoryMinLevel = 2;
  static const int observatoryLegacy = 2;
  static const int observatoryForecastRounds = 2;

  // ---- Shared projects --------------------------------------------------
  /// Cost of the next level of [p] when it is currently at [currentLevel] (0 or 1).
  static ResourceBag projectCost(ProjectType p, int currentLevel) {
    final costs = switch (p) {
      ProjectType.seaWall => [ResourceBag.of(stone: 3, timber: 1), ResourceBag.of(stone: 4, coal: 2)],
      ProjectType.lavaChannels => [
          ResourceBag.of(stone: 2, coal: 2),
          ResourceBag.of(stone: 3, coal: 2, obsidian: 1),
        ],
      ProjectType.stormShelters => [ResourceBag.of(timber: 3, stone: 1), ResourceBag.of(timber: 3, stone: 3)],
      ProjectType.firebreaks => [
          ResourceBag.of(timber: 2, stone: 2),
          ResourceBag.of(stone: 2, coal: 2, grain: 2),
        ],
      ProjectType.hospital => [ResourceBag.of(grain: 2, fish: 2), ResourceBag.of(grain: 3, fish: 3)],
      ProjectType.granary => [ResourceBag.of(timber: 2, grain: 2), ResourceBag.of(stone: 2, grain: 4)],
      ProjectType.deepFoundations => [ResourceBag.of(stone: 3, coal: 1), ResourceBag.of(stone: 3, coal: 3)],
    };
    return costs[currentLevel].copy();
  }

  static ResourceBag restorationCost() => ResourceBag.of(grain: 2, timber: 2, stone: 1);
  static const int restorationHonor = 5;
  static const int hospitalCureFood = 3;

  // ---- Honor --------------------------------------------------------------
  static const int honorPerBasic = 1;
  static const int honorPerObsidian = 2;
  static const int topContributorBonus = 2;
  static const int aidHonorCapPerRound = 4;
  static const int wrongAccusationPenalty = 3;
  static const int wronglyAccusedBonus = 3;
  static const int failedAccusationPenalty = 1;

  static int honorValue(ResourceBag b) =>
      b.basicTotal * honorPerBasic + b[Resource.obsidian] * honorPerObsidian;

  // ---- Factions -------------------------------------------------------------
  static ResourceBag brewCost() => ResourceBag.of(grain: 1, fish: 1);
  static const int brewMaxPerRound = 2;
  static const int maxFishingGrounds = 2;

  /// Extra Stone each Deepminers building on Mountains produces.
  static const int deepminersMountainStone = 1;

  /// Mariners may build on coastal tiles this close to one of their buildings.
  static const int marinersCoastalReach = 2;

  /// Deepminers trade Coal at the Market at this rate instead of [marketRate]. It was 2 (a
  /// perk) until December 2026: once players sold their late-game surplus, Deepminers won far
  /// too often (GDD section 19). Kept as a setting so play-tests can tune it again.
  static const int deepminersCoalRate = 3;
  static const int deepminersQuakeCoal = 2;
  static const int deepminersQuakeCoalMax = 6;
  static const int stormcallerSteerLanes = 1;
  static const int weatherTowerSteerLanes = 2;

  // ---- Disasters & Salvager -----------------------------------------------------
  static const int infectionPenalty = 2;
  static const int ominousCards = 2;
  static const int scavengeMax = 3;

  /// Whether new matches use only the disasters some faction in play profits from or fears
  /// ([GameConfig.relevantDisasters]). Asked for by the designers for 3 players (December 2026).
  static bool relevantDisastersByDefault(int players) => players == 3;

  /// Severity pile drawn from in [round], or null if no disaster that round.
  static int? severityForRound(int round, int rounds) =>
      round <= 2 ? null : (round == 3 ? 1 : (round < tideStart(rounds) ? 2 : 3));

  // ---- Scoring ------------------------------------------------------------
  static const int factionGoalLegacy = 3;

  /// Faction goals (GDD section 7), tuned with the simulator toward ~50% completion.
  static const int deepminersGoalTiles = 3; // buildings on Mountains or Hills
  static const int healersGoalCures = 2; // Cures you brewed that someone used
  static const int marinersGoalTiles = 6; // coastal buildings or Stilt Villages
  static const int stormcallersGoalHits = 2; // other players' buildings damaged by cyclones
  static const int ashbornGoalTiles = 3; // buildings on Ashland or Obsidian Fields
  static const int objectiveLegacy = 4;
  static const int honorPerLegacy = 3;

  // ---- Setup / map ------------------------------------------------------------
  static const int startMinDistance = 2;

  static Map<Terrain, int> islandMix(int players) => switch (players) {
        3 => {
            Terrain.volcano: 1,
            Terrain.forest: 4,
            Terrain.fields: 4,
            Terrain.hills: 4,
            Terrain.mountains: 3,
            Terrain.beach: 3,
          },
        4 => {
            Terrain.volcano: 1,
            Terrain.forest: 5,
            Terrain.fields: 5,
            Terrain.hills: 5,
            Terrain.mountains: 4,
            Terrain.beach: 5,
          },
        5 => {
            Terrain.volcano: 1,
            Terrain.forest: 7,
            Terrain.fields: 6,
            Terrain.hills: 6,
            Terrain.mountains: 5,
            Terrain.beach: 6,
          },
        _ => throw ArgumentError.value(players, 'players'),
      };
}
