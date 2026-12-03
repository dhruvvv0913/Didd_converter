import 'package:flutter/material.dart';
import 'package:game_core/game_core.dart';

import 'common.dart';
import 'style.dart';

/// Faction draft, secret objective and starting placement.
class SetupPanel extends StatelessWidget {
  const SetupPanel({super.key, required this.view, required this.perform});

  final PlayerView view;
  final String? Function(GameAction) perform;

  @override
  Widget build(BuildContext context) {
    final s = view.state;
    final me = view.me;
    void act(GameAction a) => showError(context, perform(a));
    final children = switch (s.phase) {
      Phase.factionDraft => _draft(s, me, act),
      Phase.objectives => _objectives(me, act),
      Phase.placement => _placement(s, me),
      _ => const <Widget>[],
    };
    return ListView(padding: const EdgeInsets.all(12), children: children);
  }

  List<Widget> _draft(GameState s, Player me, void Function(GameAction) act) {
    final picker = s.draftOrder[s.draftIndex];
    final taken = {for (final p in s.players) if (p.faction != null) p.faction!: p};
    return [
      Text(
        picker == me.id ? 'Pick your faction' : 'Waiting for ${s.players[picker].name} to pick…',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      const Text('Each faction thrives in one kind of disaster and fears another.', style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 8),
      for (final f in Faction.values)
        Card(
          color: taken.containsKey(f) ? Colors.white10 : null,
          child: ListTile(
            enabled: picker == me.id && !taken.containsKey(f),
            onTap: () => act(PickFaction(me.id, f)),
            leading: Icon(Style.factionIcon(f), size: 30, color: taken[f] == null ? null : Style.player(taken[f]!.id)),
            title: Text(taken[f] == null ? f.label : '${f.label} · ${taken[f]!.name}'),
            subtitle: Text(
              'Thrives: ${f.thrives.map((d) => d.label).join(', ')} · Fears: ${f.fears.label}\n${Style.factionSummary(f)}',
            ),
            isThreeLine: true,
          ),
        ),
    ];
  }

  List<Widget> _objectives(Player me, void Function(GameAction) act) => [
        if (me.objective == null) ...[
          const Text('Choose a secret objective', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const Text('Worth +${Rules.objectiveLegacy} Legacy at the end if you achieve it. Nobody else sees it.',
              style: TextStyle(color: Colors.white70)),
          const SizedBox(height: 8),
          for (final o in me.dealtObjectives)
            Card(
              child: ListTile(
                leading: const Icon(Icons.flag),
                title: Text(o.label),
                subtitle: Text(o.description),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => act(KeepObjective(me.id, o)),
              ),
            ),
        ] else
          Card(
            child: ListTile(
              leading: const Icon(Icons.hourglass_top),
              title: Text('You kept "${me.objective!.label}"'),
              subtitle: const Text('Waiting for the others. Then the hidden Salvager is chosen in secret.'),
            ),
          ),
      ];

  List<Widget> _placement(GameState s, Player me) {
    final step = s.placementOrder[s.placementIndex];
    final what = step.settlement ? 'Settlement' : 'Outpost';
    return [
      Text(
        step.player == me.id ? 'Place your starting $what' : 'Waiting for ${s.players[step.player].name} to place a $what…',
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      Text(
        step.player == me.id
            ? 'Tap a glowing tile on the map. Mix terrains: you need Timber, Stone, Grain, Fish and Coal. '
                'Coastal tiles are exposed to Floods; tiles near the Volcano to lava.'
            : 'Placement snakes around the table: everyone places a Settlement, then an Outpost in reverse order.',
        style: const TextStyle(color: Colors.white70),
      ),
      const SizedBox(height: 12),
      if (me.faction != null)
        Card(
          child: ListTile(
            leading: Icon(Style.factionIcon(me.faction!), color: Style.player(me.id)),
            title: Text('You are the ${me.faction!.label}'),
            subtitle: Text(Style.factionSummary(me.faction!)),
          ),
        ),
      _loyaltyCard(me),
    ];
  }

  Widget _loyaltyCard(Player me) => me.loyalty == Loyalty.salvager
      ? const Card(
          color: Color(0xFF5B1A1A),
          child: ListTile(
            leading: Icon(Icons.visibility_off),
            title: Text('Secret: you are the SALVAGER'),
            subtitle: Text('You win only if the island collapses while nobody has exposed you. Act like an Islander.'),
          ),
        )
      : const Card(
          child: ListTile(
            leading: Icon(Icons.handshake),
            title: Text('You are an Islander'),
            subtitle: Text('There may be a hidden Salvager at the table who wants the island to collapse.'),
          ),
        );
}
