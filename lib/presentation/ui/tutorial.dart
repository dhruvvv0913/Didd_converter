import 'package:flutter/material.dart';
import '../../core/game_core.dart';
import '../../data/datasources/session.dart';

/// One step of the first-game walkthrough.
class Lesson {
  const Lesson(this.id, this.title, this.text);

  final String id;
  final String title;
  final String text;
}

/// The lesson for what [view] shows right now, skipping those in [seen]. The walkthrough
/// follows the match: each lesson appears the first time its situation comes up.
Lesson? lessonFor(PlayerView view, Set<String> seen) {
  final s = view.state;
  final me = view.me;
  final candidates = <Lesson>[
    if (s.phase == Phase.factionDraft)
      const Lesson(
        'draft',
        'Welcome! First, pick a faction',
        'Each faction thrives on one disaster (it profits when it strikes) and fears another (it is hit harder). '
            'Each also has a once-per-era ability and a goal worth +${Rules.factionGoalLegacy} Legacy. '
            'Players pick in turn; when it is your turn, tap a faction to choose it.',
      ),
    if (s.phase == Phase.objectives)
      const Lesson(
        'objectives',
        'Keep a secret objective',
        'Choose one. Nobody else sees it, and completing it is worth +${Rules.objectiveLegacy} Legacy at the end. '
            'Legacy decides the winner when the island survives.',
      ),
    if (s.phase == Phase.placement)
      const Lesson(
        'placement',
        'Place your first buildings',
        'Tap a glowing tile. Every building produces its tile\'s resource each round, so try to cover different '
            'resources and trade for the rest. You can pinch and drag the map, and tap any tile to read about it.',
      ),
    if (s.phase.index >= Phase.forecast.index && s.phase != Phase.gameOver)
      Lesson(
        'loyalty',
        me.loyalty == Loyalty.salvager ? 'You are the Salvager' : 'You are an Islander',
        me.loyalty == Loyalty.salvager
            ? 'You win only if the island collapses while nobody has exposed you. Look helpful, and look at the '
                'You tab for your secret powers.'
            : 'Work with the others to keep the island alive for ${Rules.totalRounds} rounds. But one player may '
                'secretly be the Salvager, who wins only if the island collapses. Watch who pledges and who doesn\'t.',
      ),
    if (s.phase == Phase.forecast && s.current == null)
      const Lesson(
        'calm',
        'A calm round',
        'Every round starts with production (your buildings fill your hand), then a forecast of the disaster. '
            'The first disaster comes in round 3, so use these calm rounds to trade and build. Press Continue.',
      ),
    if (s.phase == Phase.forecast && s.current != null)
      const Lesson(
        'disaster',
        'A disaster is coming',
        'Red tiles on the map are in its path. Its strength is its Severity minus the level of the matching '
            'shared defense. Whatever gets through damages buildings and raises the Collapse meter. If Collapse '
            'reaches the limit, the island sinks.',
      ),
    if (s.phase == Phase.negotiate)
      const Lesson(
        'negotiate',
        'Negotiate: trade and help',
        'Use the Trade tab to offer deals to anyone; completed deals are public. Gifts earn Honor (up to '
            '${Rules.aidHonorCapPerRound} a round), and the Market swaps ${Rules.marketRate} of one resource for 1 '
            'of another. Press Done when you have finished.',
      ),
    if (s.phase == Phase.negotiate && Rules.isEraEnd(s.round))
      Lesson(
        'feeding',
        'Feeding time',
        'This is the last round of the era. At its end Settlements eat 1 Food and Citadels 2 (Grain or Fish). '
            'Without it they shrink. You need ${foodUpkeepFor(s, me.id)} Food and have ${me.res.food}.',
      ),
    if (s.phase == Phase.act)
      const Lesson(
        'act',
        'Act: secret orders',
        'Queue orders: build Outposts next to your buildings, upgrade them, pledge resources to the shared '
            'defenses, or perform the Rite of Restoration to lower Collapse. Everyone\'s orders resolve together '
            'when all are sent. Not sure? Press Advisor, then adjust and send.',
      ),
    if (s.projects.values.any((p) => p.crumbled) && s.phase != Phase.gameOver)
      const Lesson(
        'crumble',
        'A defense crumbled!',
        'Someone pledged rotten materials: the project was weaker than it looked. That is the Salvager\'s work. '
            'Open the Players tab to see the evidence; you may accuse one player once per game, and the others vote.',
      ),
  ];
  return candidates.where((l) => !seen.contains(l.id)).firstOrNull;
}

/// The walkthrough card above the phase panel, shown only in a tutorial match.
class TutorialCard extends StatelessWidget {
  const TutorialCard({super.key, required this.session, required this.view});

  final MatchSession session;
  final PlayerView view;

  @override
  Widget build(BuildContext context) {
    if (!session.tutorial) return const SizedBox.shrink();
    final lesson = lessonFor(view, session.lessonsSeen);
    if (lesson == null) return const SizedBox.shrink();
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF2B2A4A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.4)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The button sits in the header so it stays reachable however long the text is.
        Row(children: [
          const Icon(Icons.school, size: 18, color: Colors.amberAccent),
          const SizedBox(width: 8),
          Expanded(child: Text(lesson.title, style: const TextStyle(fontWeight: FontWeight.bold))),
          TextButton(onPressed: () => session.dismissLesson(lesson.id), child: const Text('Got it')),
        ]),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: 8),
            child: Text(lesson.text),
          ),
        ),
      ]),
    );
  }
}
