import 'package:flutter/material.dart';
import '../../core/game_core.dart';
import '../../core/prefs.dart';
import 'common.dart';

export '../../core/prefs.dart' show Prefs;


/// The tiles this round's disaster will probably hit, as far as [s] shows.
Set<Hex> likelyHits(GameState s) {
  final cur = s.current;
  if (cur == null) return const {};
  final e = estimatedSeverity(s);
  final n = cur.card.type == DisasterType.cyclone ? e * 2 : e;
  return cur.targets.take(n).toSet();
}

/// Up to two short, situation-specific hints for the viewer.
/// [queuedOrders]: how many orders the player has drafted in the Act phase.
List<String> coachTips(PlayerView view, {int queuedOrders = 0}) {
  final s = view.state;
  final me = view.me;
  final tips = <String>[];
  final cur = s.current;
  final f = me.faction;
  final salvager = me.isActiveSalvager;
  final feedingNow = Rules.isEraEnd(s.round);
  final food = foodUpkeepFor(s, me.id);
  final pressure = s.collapseLimit == 0 ? 0.0 : s.collapse / s.collapseLimit;

  switch (s.phase) {
    case Phase.forecast:
      if (cur == null) {
        tips.add(s.round < 3
            ? 'Calm rounds: build and trade freely. The first disaster arrives in round 3.'
            : 'No disaster this round. A good moment to build up the defenses.');
      } else {
        final defense = ProjectType.forDisaster(cur.card.type);
        final mine = likelyHits(s).where((h) => s.tiles[h]?.owner == me.id).length;
        if (mine > 0 && !salvager) {
          tips.add('$mine of your buildings ${mine == 1 ? 'is' : 'are'} on red tiles. Every level of the '
              '${defense.label} weakens the strike for everyone, so pledge in the Act phase or ask others to.');
        }
        if (f != null && f.fears == cur.card.type) {
          tips.add('Your faction fears the ${cur.card.type.label}: it hits you harder than anyone.');
        } else if (f != null && f.thrives.contains(cur.card.type)) {
          tips.add('Your faction thrives on the ${cur.card.type.label}: you will profit when it strikes.');
        }
        if (cur.card.type == DisasterType.plague) {
          tips.add('The Plague infects the busiest traders. A Cure or the Hospital protects you.');
        }
      }
      final next = (me.res + productionFor(s, me.id)).basicTotal;
      if (next > me.storageLimit) {
        tips.add('Production brings you to $next resources, and your storehouses keep ${me.storageLimit} '
            'at the end of the round. Plan to trade, gift or spend ${next - me.storageLimit}.');
      }
    case Phase.negotiate:
      if (feedingNow && me.res.food < food) {
        tips.add('Feeding at the end of this round: you need $food Food (Grain or Fish) and have '
            '${me.res.food}. Trade for it or your buildings shrink.');
      }
      // (A hand over the storehouse limit gets its own card in the Trade tab.)
      if (s.round <= 4) tips.add('Not sure what to trade? Press Suggest for an idea, then adjust it before you send it.');
      tips.add('Completed trades are public. Gifts earn Honor (up to ${Rules.aidHonorCapPerRound} a round), '
          'which decides the winner if the island collapses.');
    case Phase.act:
      if (queuedOrders == 0) tips.add('Not sure what to do? Press Advisor for suggested orders, then adjust them.');
      if (pressure >= 0.6 && !salvager) {
        tips.add('Collapse is at ${s.collapse}/${s.collapseLimit}. A Rite of Restoration lowers it by 1.');
      }
      if (feedingNow && me.res.food < food) {
        tips.add('Feeding at the end of this round: keep $food Food or your buildings shrink.');
      }
      // Production already came in when the Forecast ended; the limit applies after orders.
      if (queuedOrders == 0 && me.res.basicTotal > me.storageLimit) tips.add(_overflowTip(me));
      if (salvager) {
        tips.add('As the Salvager, you win only if Collapse reaches ${s.collapseLimit} while you are unexposed. '
            'Pledging too little looks suspicious.');
      }
    case Phase.factionDraft || Phase.objectives || Phase.placement || Phase.gameOver:
      break;
  }
  return tips.take(2).toList();
}

String _overflowTip(Player me) {
  final extra = me.res.basicTotal - me.storageLimit;
  return 'You hold ${me.res.basicTotal} resources and your storehouses keep ${me.storageLimit}: '
      'queue orders that spend $extra, or the extra is lost at the end of the round.';
}

/// A dismissible hint card shown above the phase panel.
class CoachCard extends StatefulWidget {
  const CoachCard({super.key, required this.view, this.queuedOrders = 0});

  final PlayerView view;
  final int queuedOrders;

  @override
  State<CoachCard> createState() => _CoachCardState();
}

class _CoachCardState extends State<CoachCard> {
  /// The tips the player opened with "more"; a different set starts folded again.
  String? _expandedFor;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Prefs.showTips,
      builder: (context, show, _) {
        final tips = show ? coachTips(widget.view, queuedOrders: widget.queuedOrders) : const <String>[];
        if (tips.isEmpty) return const SizedBox.shrink();
        // On a phone the panel under the map is short: show one tip and fold the rest away.
        final short = MediaQuery.sizeOf(context).height < 900;
        final key = tips.join('|');
        final folded = short && tips.length > 1 && _expandedFor != key;
        final shown = folded ? tips.take(1) : tips;
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(
            color: const Color(0xFF1C3B36),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.tealAccent.withValues(alpha: 0.3)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 2), child: Icon(Icons.lightbulb_outline, size: 18, color: Colors.tealAccent)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final t in shown) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(t)),
                if (folded)
                  InkWell(
                    onTap: () => setState(() => _expandedFor = key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        tips.length == 2 ? 'Show 1 more tip' : 'Show ${tips.length - 1} more tips',
                        style: const TextStyle(color: Colors.tealAccent, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ]),
            ),
            IconButton(
              tooltip: 'Hide tips (turn them back on from the menu)',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: () => Prefs.showTips.value = false,
              icon: const Icon(Icons.close),
            ),
          ]),
        );
      },
    );
  }
}
