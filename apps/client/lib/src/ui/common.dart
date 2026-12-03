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
