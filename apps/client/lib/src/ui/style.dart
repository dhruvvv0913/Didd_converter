import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

/// Colours, icons and short texts shared by every screen.
abstract final class Style {
  static const sea = Color(0xFF0B3D61);
  static const seaLight = Color(0xFF15557F);

  static const playerColors = [
    Color(0xFFE53935),
    Color(0xFF1E88E5),
    Color(0xFFFFB300),
    Color(0xFF8E24AA),
    Color(0xFF00ACC1),
  ];

  static Color player(int id) => playerColors[id % playerColors.length];

  static Color terrain(Terrain t) => switch (t) {
        Terrain.forest => const Color(0xFF2E7D32),
        Terrain.fields => const Color(0xFFD4B24C),
        Terrain.hills => const Color(0xFF9C7A5B),
        Terrain.mountains => const Color(0xFF6F7F8C),
        Terrain.beach => const Color(0xFFE8D7A0),
        Terrain.volcano => const Color(0xFF5D1F1A),
        Terrain.obsidianField => const Color(0xFF2B2F36),
        Terrain.ashland => const Color(0xFF8A817A),
        Terrain.shallows => const Color(0xFF3E8FBF),
      };

  static IconData terrainIcon(Terrain t) => switch (t) {
        Terrain.forest => Icons.park,
        Terrain.fields => Icons.grass,
        Terrain.hills => Icons.landscape,
        Terrain.mountains => Icons.terrain,
        Terrain.beach => Icons.beach_access,
        Terrain.volcano => Icons.volcano,
        Terrain.obsidianField => Icons.diamond,
        Terrain.ashland => Icons.whatshot,
        Terrain.shallows => Icons.waves,
      };

  static IconData resourceIcon(Resource r) => switch (r) {
        Resource.timber => Icons.park,
        Resource.stone => Icons.landscape,
        Resource.grain => Icons.grass,
        Resource.fish => Icons.set_meal,
        Resource.coal => Icons.local_fire_department,
        Resource.obsidian => Icons.diamond,
      };

  static Color resourceColor(Resource r) => switch (r) {
        Resource.timber => const Color(0xFF66BB6A),
        Resource.stone => const Color(0xFFBCAAA4),
        Resource.grain => const Color(0xFFFFD54F),
        Resource.fish => const Color(0xFF4FC3F7),
        Resource.coal => const Color(0xFFFF8A65),
        Resource.obsidian => const Color(0xFFB39DDB),
      };

  static IconData disasterIcon(DisasterType d) => switch (d) {
        DisasterType.flood => Icons.flood,
        DisasterType.volcano => Icons.volcano,
        DisasterType.cyclone => Icons.cyclone,
        DisasterType.wildfire => Icons.local_fire_department,
        DisasterType.plague => Icons.coronavirus,
        DisasterType.drought => Icons.wb_sunny,
        DisasterType.earthquake => Icons.vibration,
      };

  static IconData projectIcon(ProjectType p) => switch (p) {
        ProjectType.seaWall => Icons.fence,
        ProjectType.lavaChannels => Icons.water,
        ProjectType.stormShelters => Icons.night_shelter,
        ProjectType.firebreaks => Icons.fire_extinguisher,
        ProjectType.hospital => Icons.local_hospital,
        ProjectType.granary => Icons.warehouse,
        ProjectType.deepFoundations => Icons.foundation,
      };

  static IconData factionIcon(Faction f) => switch (f) {
        Faction.deepminers => Icons.hardware,
        Faction.healers => Icons.healing,
        Faction.mariners => Icons.anchor,
        Faction.stormcallers => Icons.air,
        Faction.ashborn => Icons.local_fire_department,
      };

  static String phaseName(Phase p) => switch (p) {
        Phase.factionDraft => 'Faction draft',
        Phase.objectives => 'Secret objective',
        Phase.placement => 'Placement',
        Phase.forecast => 'Forecast',
        Phase.negotiate => 'Negotiate',
        Phase.act => 'Act',
        Phase.gameOver => 'Game over',
      };

  /// One-paragraph faction summaries for the draft and the "You" panel.
  static String factionSummary(Faction f) => switch (f) {
        Faction.deepminers => 'Mountain buildings also dig +1 Stone; sell Coal 2:1. Immune to Earthquakes and gain '
            'Coal from them. Fear Floods. Once per era: Tunnel onto any Mountain. '
            'Goal: 3 buildings on Mountains or Hills.',
        Faction.healers => 'Immune to the Plague; brew Cures (1 Grain + 1 Fish). Gain Cures when the Plague strikes. '
            'Fear the Volcano. Once per era: Quarantine a player. Goal: 2 of your Cures used.',
        Faction.mariners => 'Build on coast up to 2 tiles away; Fishing Grounds. Flooded buildings survive as Stilt '
            'Villages, and floods bring Fish. Fear Cyclones. Once per era: Smuggle a trade. '
            'Goal: 6 coastal buildings.',
        Faction.stormcallers => 'See Cyclones coming; steer them and gain resources from them. Fear Wildfire. '
            'Once per era: Gust a Flood, Fire or Quake target. Goal: Cyclones damage 2 rival buildings.',
        Faction.ashborn => 'Obsidian Fields produce +1; cheap Outposts on ash, obsidian and ruins. Immune to fire and '
            'lava. Fear Drought. Once per era: Controlled Burn. Goal: 3 Ashland/Obsidian buildings.',
      };
}

/// A compact row of resource counts.
class BagView extends StatelessWidget {
  const BagView(this.bag, {super.key, this.size = 16, this.showZero = false, this.dense = false});

  final ResourceBag bag;
  final double size;
  final bool showZero;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final r in Resource.values)
        if (showZero || bag[r] != 0) r,
    ];
    if (items.isEmpty) return Text('nothing', style: TextStyle(fontSize: size * 0.8, color: Colors.white54));
    return Wrap(
      spacing: dense ? 6 : 10,
      runSpacing: 4,
      children: [
        for (final r in items)
          Tooltip(
            message: r.label,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Style.resourceIcon(r), size: size, color: Style.resourceColor(r)),
              const SizedBox(width: 2),
              Text('${bag[r]}', style: TextStyle(fontSize: size * 0.85, fontWeight: FontWeight.w600)),
            ]),
          ),
      ],
    );
  }
}

/// Edits a bag of resources with +/- buttons, each line capped by [max].
class BagEditor extends StatelessWidget {
  const BagEditor({
    super.key,
    required this.value,
    required this.max,
    required this.onChanged,
    this.resources = Resource.values,
    this.showMax = false,
  });

  final ResourceBag value;
  final ResourceBag max;

  /// Show "chosen/available" (e.g. what you hold when giving).
  final bool showMax;
  final List<Resource> resources;
  final ValueChanged<ResourceBag> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final r in resources)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Style.resourceIcon(r), size: 16, color: Style.resourceColor(r)),
              IconButton(
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                tooltip: 'Less ${r.label}',
                onPressed: value[r] > 0 ? () => onChanged(value.copy()..[r] = value[r] - 1) : null,
                icon: const Icon(Icons.remove),
              ),
              Text.rich(TextSpan(children: [
                TextSpan(text: '${value[r]}', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (showMax) TextSpan(text: '/${max[r]}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
              ])),
              IconButton(
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                tooltip: 'More ${r.label}',
                onPressed: value[r] < max[r] ? () => onChanged(value.copy()..[r] = value[r] + 1) : null,
                icon: const Icon(Icons.add),
              ),
            ]),
          ),
      ],
    );
  }
}
