import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import 'home_screen.dart';

/// Back to the main menu, even when this screen was opened directly from a link.
void goHome(BuildContext context) {
  final nav = Navigator.of(context);
  if (nav.canPop()) {
    nav.pop();
  } else {
    nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => const HomeScreen()));
  }
}

/// Name and rough duration of a match length, for the setup screens and the lobby.
String roundsLabel(int rounds) => switch (rounds) {
      12 => 'Standard',
      16 => 'Long',
      _ => 'Epic',
    };

/// About how long a match of [rounds] takes on standard timers (2 min 40 s a round + setup).
int roundsMinutes(int rounds) => (rounds * 160 / 60 + 3).round();

/// Chooses the match length: 12 (the designed game), 16 or 20 rounds.
class RoundsPicker extends StatelessWidget {
  const RoundsPicker({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Match length (rounds)', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 6),
      SegmentedButton<int>(
        segments: [
          for (final r in Rules.roundOptions) ButtonSegment(value: r, label: Text('$r')),
        ],
        selected: {value},
        onSelectionChanged: (v) => onChanged(v.first),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          '${roundsLabel(value)}: about ${roundsMinutes(value)} min on standard timers.'
          '${value > Rules.defaultRounds ? ' After round 12 the storms keep growing (play-test option).' : ''}',
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      ),
    ]);
  }
}

void showError(BuildContext context, String? error) {
  if (error == null) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(error), behavior: SnackBarBehavior.floating));
}

String orderLabel(ActOrder o, GameState s) => switch (o) {
      BuildOutpost(:final hex) => 'Outpost on ${s.tiles[hex]!.terrain.label} $hex',
      RefugeeOutpost(:final hex) => 'Free refugee Outpost on $hex',
      Tunnel(:final hex) => 'Tunnel to Mountain $hex',
      Upgrade(:final hex) => 'Upgrade $hex to ${Rules.buildingNames[math.min(3, s.tiles[hex]!.level + 1)]}',
      BuildObservatory(:final hex) => 'Build the Observatory at $hex',
      ControlledBurn(:final hex) => 'Controlled Burn of $hex',
      BuildImprovement(:final improvement, :final hex) => 'Build a ${improvement.label} at $hex',
      Contribute(:final project, :final bag) => 'Pledge $bag to the ${project.label}',
      RottenPledge(:final project, :final bag) => 'ROTTEN pledge of $bag to the ${project.label}',
      Restore() => 'Rite of Restoration',
      UseCure() => 'Use a Cure',
      HospitalCure() => 'Cure yourself at the Hospital',
      Brew(:final count) => 'Brew $count Cure${count > 1 ? 's' : ''}',
      CastOmen() => 'Cast an Omen (+1 Severity)',
    };

/// Hexes an order points at, for highlighting on the board.
Hex? orderHex(ActOrder o) => switch (o) {
      BuildOutpost(:final hex) ||
      RefugeeOutpost(:final hex) ||
      Tunnel(:final hex) ||
      Upgrade(:final hex) ||
      BuildObservatory(:final hex) ||
      ControlledBurn(:final hex) ||
      BuildImprovement(:final hex) =>
        hex,
      _ => null,
    };

String tileDescription(GameState s, Hex h) {
  final t = s.tiles[h]!;
  final parts = <String>[
    t.terrain.label,
    if (t.terrain.produces != null && t.terrain != Terrain.shallows) 'produces ${t.terrain.produces!.label}',
    if (t.hasBuilding) '${s.players[t.owner!].name}\'s ${t.stilt ? 'Stilt ' : ''}${Rules.buildingNames[t.level]}',
    if (s.observatory == h) 'the Observatory',
    if (t.cracked) 'cracked',
    if (t.smolderRound >= s.round) 'smoldering',
    if (t.ruined && !t.hasBuilding) 'ruins',
    if (t.fireproof) 'fireproof',
    if (isCoastal(s, h)) 'coastal',
  ];
  return parts.join(' · ');
}

/// The rough Effective Severity this round, from what [s] shows.
int estimatedSeverity(GameState s) {
  final cur = s.current;
  if (cur == null) return 0;
  final defense = s.projects[ProjectType.forDisaster(cur.card.type)]!;
  return math.max(0, cur.card.severity + chainBonus(s, cur.card.type) + (cur.omen ? 1 : 0) - defense.trueLevel);
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Row(children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(letterSpacing: 1.1, color: Colors.white60),
          ),
        ),
        ?trailing,
      ]),
    );
  }
}
