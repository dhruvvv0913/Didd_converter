import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

/// A short "How to play", built from the same numbers the engine uses.
class RulesDialog extends StatelessWidget {
  const RulesDialog({super.key});

  static final List<(String, String)> sections = [
    (
      'The goal',
      'A storm-battered island must survive ${Rules.defaultRounds} rounds of disasters (16 or 20 in a long match). Every disaster that gets '
          'through the defenses raises the Collapse meter. If it reaches the limit '
          '(${Rules.collapseLimit(3)} / ${Rules.collapseLimit(4)} / ${Rules.collapseLimit(5)} for 3 / 4 / 5 players; 1 more in a long match), '
          'the island collapses and the game ends at once.',
    ),
    (
      'Who wins',
      'Island survives: the Islander with the most Legacy wins.\n'
          'Island collapses: a hidden Salvager who was never exposed wins alone. '
          'If there is none, the player with the most Honor wins.',
    ),
    (
      'A round',
      '1. Forecast: see this round\'s disaster and the tiles it targets (red on the map). Use forecast abilities.\n'
          '2. Produce: each building yields its tile\'s resource (Outpost 1, Settlement 2, Citadel 3).\n'
          '3. Negotiate: trade with anyone (completed deals are public), give gifts for Honor, use the '
          'Market (${Rules.marketRate}:1), or accuse someone of being the Salvager.\n'
          '4. Act: secretly queue orders: build, upgrade, pledge to shared defenses, perform the Rite of '
          'Restoration. Everyone\'s orders resolve together.\n'
          '5. Strike: the disaster hits. Its strength is its Severity minus the matching defense level '
          '(plus chain reactions). Collapse rises by that much.\n'
          '6. Upkeep: keep at most ${Rules.storageLimit} basic resources. At the end of each era, Settlements eat 1 '
          'Food and Citadels 2, or they are downgraded.',
    ),
    (
      'Eras',
      'Calm (rounds 1–3): the first disaster arrives in round 3.\n'
          'Unrest (4–8): stronger disasters.\n'
          'Great Tide (9–12): the strongest disasters, and Collapse +1 every round unless the Sea Wall is complete.\n'
          'Long matches (16 or 20 rounds) stretch the Unrest and the Great Tide, and after round 12 every '
          'second disaster is 1 Severity stronger.',
    ),
    (
      'Shared defenses',
      'Seven projects each blunt one disaster: Sea Wall (Flood), Lava Channels (Volcano), Storm Shelters (Cyclone), '
          'Firebreaks (Wildfire), Hospital (Plague), Granary (Drought), Deep Foundations (Earthquake). Each has 2 '
          'levels. Pledging earns Honor (1 per basic resource, 2 per Obsidian) and the top contributor gets a bonus. '
          'With 3 players, only the disasters your factions profit from or fear can strike, so only their '
          'defenses (and the Sea Wall) are built.',
    ),
    (
      'Legacy',
      'Outpost 1, Settlement 2, Citadel 4. Observatory +${Rules.observatoryLegacy}. Faction goal '
          '+${Rules.factionGoalLegacy}. Secret objective +${Rules.objectiveLegacy}. Every ${Rules.honorPerLegacy} '
          'Honor is worth 1 Legacy.',
    ),
    (
      'Factions',
      'Each faction thrives in one disaster (it profits from it) and fears another (it is hit harder). '
          'Each has a once-per-era ability and a goal. Read your faction card in the You tab.',
    ),
    (
      'The Salvager',
      'In most games one player is secretly the Salvager (more likely with more players). They gain from '
          'ruins, can secretly strengthen a disaster with an Omen once per era (with 3 players, not in the Calm era), and can make one Rotten Pledge '
          'that looks real but adds nothing. A strike can reveal a rotten defense: it "crumbles" and everyone '
          'sees who pledged to it.\n'
          'Accusations: each player may accuse once per game. The others vote; a majority exposes a Salvager. '
          'A wrong accusation costs the accuser ${Rules.wrongAccusationPenalty} Honor.',
    ),
    (
      'The Rite of Restoration',
      'Pay ${Rules.restorationCost()} to lower Collapse by 1 and gain ${Rules.restorationHonor} Honor. '
          'Only one player per round can perform it: the first in turn order. The others keep their resources.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('How to play'),
      content: SizedBox(
        width: 560,
        child: ListView(shrinkWrap: true, children: [
          for (final (title, body) in sections) ...[
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 4),
            Text(body),
            const SizedBox(height: 14),
          ],
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}
