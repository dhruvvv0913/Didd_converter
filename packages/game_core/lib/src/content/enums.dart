/// Every resource in the game. The first five are "basic".
enum Resource {
  timber('Timber'),
  stone('Stone'),
  grain('Grain'),
  fish('Fish'),
  coal('Coal'),
  obsidian('Obsidian');

  const Resource(this.label);
  final String label;

  bool get isBasic => this != obsidian;
  bool get isFood => this == grain || this == fish;

  static const List<Resource> basics = [timber, stone, grain, fish, coal];
}

enum Terrain {
  forest('Forest', Resource.timber),
  fields('Fields', Resource.grain),
  hills('Hills', Resource.stone),
  mountains('Mountains', Resource.coal),
  beach('Beach', Resource.fish),
  volcano('Volcano', null),
  obsidianField('Obsidian Field', Resource.obsidian),
  ashland('Ashland', Resource.grain),

  /// A sunken tile. Counts as sea. Only Mariners' Stilt Villages stand on it.
  shallows('Shallows', Resource.fish);

  const Terrain(this.label, this.produces);
  final String label;
  final Resource? produces;

  bool get isLand => this != shallows;
}

enum DisasterType {
  flood('Flood'),
  volcano('Volcano'),
  cyclone('Cyclone'),
  wildfire('Wildfire'),
  plague('Plague'),
  drought('Drought'),
  earthquake('Earthquake');

  const DisasterType(this.label);
  final String label;
}

enum ProjectType {
  seaWall('Sea Wall', DisasterType.flood),
  lavaChannels('Lava Channels', DisasterType.volcano),
  stormShelters('Storm Shelters', DisasterType.cyclone),
  firebreaks('Firebreaks', DisasterType.wildfire),
  hospital('Hospital', DisasterType.plague),
  granary('Granary', DisasterType.drought),
  deepFoundations('Deep Foundations', DisasterType.earthquake);

  const ProjectType(this.label, this.protects);
  final String label;
  final DisasterType protects;

  static ProjectType forDisaster(DisasterType t) => values.firstWhere((p) => p.protects == t);

  static const int maxLevel = 2;
}

enum Faction {
  deepminers('Deepminers', {DisasterType.earthquake}, DisasterType.flood),
  healers('Healers', {DisasterType.plague}, DisasterType.volcano),
  mariners('Mariners', {DisasterType.flood}, DisasterType.cyclone),
  stormcallers('Stormcallers', {DisasterType.cyclone}, DisasterType.wildfire),
  ashborn('Ashborn', {DisasterType.wildfire, DisasterType.volcano}, DisasterType.drought);

  const Faction(this.label, this.thrives, this.fears);
  final String label;
  final Set<DisasterType> thrives;
  final DisasterType fears;
}

enum Loyalty { islander, salvager }

enum Improvement {
  warehouse('Warehouse'),
  weatherTower('Weather Tower');

  const Improvement(this.label);
  final String label;
}

/// Phases that wait for player input. Produce, Strike and Upkeep run automatically.
enum Phase { factionDraft, objectives, placement, forecast, negotiate, act, gameOver }

enum Objective {
  coastalBaron('Coastal Baron', 'Own 4+ coastal tiles'),
  highlander('Highlander', 'Own 3+ tiles next to the Volcano'),
  merchantPrince('Merchant Prince', 'Complete 8+ trades with players'),
  hoarder('Hoarder', 'End with 10+ basic resources'),
  masterBuilder('Master Builder', 'Own 3+ Settlements or Citadels'),
  patron('Patron', 'Top contributor to 2+ completed project levels'),
  untouched('Untouched', 'Never lose a building to a disaster'),
  rebuilder('Rebuilder', 'Build on 3+ ruined, ash or obsidian tiles'),
  diversified('Diversified', 'Own tiles producing all 5 basic resources'),
  stargazer('Stargazer', 'Own the Observatory at the end'),
  cleanBill('Clean Bill', 'Never be infected'),
  opportunist('Opportunist', 'Trigger your faction Thrive 3+ times');

  const Objective(this.label, this.description);
  final String label;
  final String description;
}
